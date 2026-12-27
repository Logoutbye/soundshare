#include "AudioBus.h"
#include <math.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>
#include <mach/mach_time.h>

// A single producer and independent cursors. A slow device can never hold up
// the producer or another listener. Pack each stereo frame in one atomic word.
enum { capacity = 32768 };
typedef union { float sample[2]; uint64_t bits; } Stereo;
struct SSBus {
    double rate;
    _Atomic uint64_t head;
    _Atomic uint64_t data[capacity];
};
struct SSReader {
    SSBus *bus;
    double cursor, step, correction;
    uint64_t start, last;
    _Atomic uint64_t maxGap, calls;
};

SSBus *SSBusCreate(double rate) {
    SSBus *bus = calloc(1, sizeof(SSBus));
    if (bus) bus->rate = rate;
    return bus;
}
uint64_t SSFrameCount(SSBus *bus) { return atomic_load(&bus->head); }
void SSBusFree(SSBus *bus) { free(bus); }

void SSPublish(SSBus *bus, const AudioBufferList *input) {
    if (!input || !input->mNumberBuffers) return;
    const AudioBuffer *a = input->mBuffers;
    bool split = a->mNumberChannels == 1;
    if (!a->mData || (!split && a->mNumberChannels != 2)) return;
    if (split && (input->mNumberBuffers < 2 || !a[1].mData ||
                  a[1].mDataByteSize != a->mDataByteSize)) return;
    const float *left = a->mData;
    const float *right = split ? a[1].mData : left + 1;
    unsigned stride = split ? 1 : 2;
    uint64_t head = atomic_load_explicit(&bus->head, memory_order_relaxed);
    for (size_t i = 0; i + stride <= a->mDataByteSize / sizeof(float); i += stride) {
        Stereo frame = { .sample = {left[i], right[i]} };
        atomic_store_explicit(&bus->data[head++ % capacity], frame.bits, memory_order_relaxed);
    }
    atomic_store_explicit(&bus->head, head, memory_order_release);
}

SSReader *SSReaderCreate(SSBus *bus, double rate) {
    SSReader *r = calloc(1, sizeof(SSReader));
    if (r) {
        r->bus = bus;
        r->step = bus->rate / rate;
        r->start = atomic_load(&bus->head);
        r->cursor = -1;
    }
    return r;
}
void SSReaderFree(SSReader *r) { free(r); }
uint64_t SSMaxGap(SSReader *r) { return atomic_load(&r->maxGap); }
uint64_t SSRenderCount(SSReader *r) { return atomic_load(&r->calls); }

OSStatus SSRender(void *context, AudioUnitRenderActionFlags *flags,
                  const AudioTimeStamp *timestamp, UInt32 busNumber,
                  UInt32 frames, AudioBufferList *buffers) {
    SSReader *r = context;
    if (!buffers || buffers->mNumberBuffers != 1 || !buffers->mBuffers[0].mData ||
        frames > buffers->mBuffers[0].mDataByteSize / sizeof(Stereo)) return kAudio_ParamError;
    uint64_t now = mach_absolute_time();
    if (r->last && now - r->last > atomic_load(&r->maxGap)) atomic_store(&r->maxGap, now - r->last);
    r->last = now;
    atomic_fetch_add_explicit(&r->calls, 1, memory_order_relaxed);
    SSBus *bus = r->bus;
    float *output = buffers->mBuffers[0].mData;
    uint64_t head = atomic_load_explicit(&bus->head, memory_order_acquire);
    // Absorb clock jitter; gradually correct differences between hardware clocks.
    double target = fmax(bus->rate * 0.06, frames * r->step * 2 + 2);
    if (r->cursor < 0 || head - r->cursor > capacity * 0.75) {
        if (head - r->start < target) {
            memset(output, 0, frames * sizeof(Stereo));
            return noErr;
        }
        r->cursor = head - target;
    }
    double error = (head - r->cursor - target) / bus->rate;
    r->correction += 0.02 * (fmax(-0.003, fmin(0.003, error * 0.2)) - r->correction);
    double step = r->step * (1 + r->correction);
    for (unsigned i = 0; i < frames; ++i) {
        uint64_t index = (uint64_t)r->cursor;
        if (index + 1 >= head) {
            memset(output + i*2, 0, (frames-i) * sizeof(Stereo));
            r->start = head;
            r->cursor = -1;
            break;
        }
        float mix = r->cursor - index;
        Stereo a = { .bits = atomic_load_explicit(&bus->data[index % capacity], memory_order_relaxed) };
        Stereo b = { .bits = atomic_load_explicit(&bus->data[(index+1) % capacity], memory_order_relaxed) };
        for (int ch = 0; ch < 2; ++ch)
            output[i*2+ch] = a.sample[ch] + mix * (b.sample[ch] - a.sample[ch]);
        r->cursor += step;
    }
    return noErr;
}
