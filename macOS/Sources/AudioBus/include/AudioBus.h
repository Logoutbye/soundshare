#pragma once
#include <AudioToolbox/AudioToolbox.h>
typedef struct SSBus SSBus;
typedef struct SSReader SSReader;
SSBus *SSBusCreate(double rate);
uint64_t SSFrameCount(SSBus *bus);
void SSBusFree(SSBus *bus);
void SSPublish(SSBus *bus, const AudioBufferList *input);
SSReader *SSReaderCreate(SSBus *bus, double rate);
void SSReaderFree(SSReader *reader);
OSStatus SSRender(void *context, AudioUnitRenderActionFlags *flags,
                  const AudioTimeStamp *timestamp, UInt32 busNumber,
                  UInt32 frames, AudioBufferList *buffers);
uint64_t SSMaxGap(SSReader *reader);
uint64_t SSRenderCount(SSReader *reader);
