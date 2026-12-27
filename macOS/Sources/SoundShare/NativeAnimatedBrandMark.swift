import SwiftUI

/// Native drawing of the supplied SVG motion for the main app window.
struct NativeAnimatedBrandMark: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var started = Date()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
            Canvas { context, size in
                let time = reduceMotion ? 10.0 : max(0, timeline.date.timeIntervalSince(started))
                var canvas = context
                canvas.scaleBy(x: size.width / 1024, y: size.height / 1024)
                canvas.fill(Path(roundedRect: CGRect(x: 0, y: 0, width: 1024, height: 1024),
                                       cornerRadius: 224), with: .color(.black))

                let left = entry(time, delay: 1.2)
                let right = entry(time, delay: 1.2)
                let leftBob = reduceMotion ? 0 : bob(time, delay: 2.5)
                let rightBob = reduceMotion ? 0 : bob(time, delay: 4.9)
                var heads = canvas
                heads.blendMode = .difference
                heads.fill(Path(ellipseIn: CGRect(x: 282 - 160 * (1 - left), y: 460 + leftBob,
                                                  width: 300, height: 300)), with: .color(.white.opacity(left)))
                heads.fill(Path(ellipseIn: CGRect(x: 442 + 160 * (1 - right), y: 460 + rightBob,
                                                  width: 300, height: 300)), with: .color(.white.opacity(right)))

                var band = Path()
                band.addArc(center: CGPoint(x: 512, y: 560), radius: 300,
                            startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
                canvas.stroke(band.trimmedPath(from: 0, to: min(1, time)), with: .color(.white),
                              style: StrokeStyle(lineWidth: 48, lineCap: .round))
                let cupOpacity = min(1, max(0, (time - 0.8) / 0.5))
                for x in [172.0, 768.0] {
                    let cup = Path(roundedRect: CGRect(x: x, y: 520, width: 84, height: 190), cornerRadius: 42)
                    canvas.fill(cup, with: .color(.white.opacity(cupOpacity)))
                }
                eye(in: canvas, from: CGPoint(x: 335 - 160 * (1 - left), y: 590 + leftBob),
                    to: CGPoint(x: 389 - 160 * (1 - left), y: 590 + leftBob),
                    control: CGPoint(x: 362 - 160 * (1 - left), y: 620 + leftBob), opacity: left,
                    blink: blink(time, delay: 2.5), centerY: 605 + leftBob)
                eye(in: canvas, from: CGPoint(x: 635 + 160 * (1 - right), y: 590 + rightBob),
                    to: CGPoint(x: 689 + 160 * (1 - right), y: 590 + rightBob),
                    control: CGPoint(x: 662 + 160 * (1 - right), y: 620 + rightBob), opacity: right,
                    blink: blink(time, delay: 4.9), centerY: 605 + rightBob)
                if !reduceMotion {
                    waves(in: canvas, time: time, delay: 2.5, left: true)
                    waves(in: canvas, time: time, delay: 4.9, left: false)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func entry(_ time: Double, delay: Double) -> Double {
        let value = min(1, max(0, (time - delay) / 1.1))
        return 1 - pow(1 - value, 3)
    }

    private func bob(_ time: Double, delay: Double) -> Double {
        guard time >= delay else { return 0 }
        let phase = (time - delay).truncatingRemainder(dividingBy: 4.8) / 4.8
        return phase < 0.5 ? -10 * sin(phase * .pi * 2) : 0
    }

    private func blink(_ time: Double, delay: Double) -> Double {
        guard time >= delay else { return 1 }
        let phase = (time - delay).truncatingRemainder(dividingBy: 4.8) / 4.8
        if phase < 0.04 { return 1 + 0.7 * phase / 0.04 }
        if phase < 0.12 { return 1.7 - 0.7 * (phase - 0.04) / 0.08 }
        return 1
    }

    private func eye(in context: GraphicsContext, from: CGPoint, to: CGPoint,
                     control: CGPoint, opacity: Double, blink: Double, centerY: Double) {
        var path = Path()
        path.move(to: from)
        path.addQuadCurve(to: to, control: control)
        var eyeContext = context
        eyeContext.translateBy(x: 0, y: centerY)
        eyeContext.scaleBy(x: 1, y: blink)
        eyeContext.translateBy(x: 0, y: -centerY)
        eyeContext.stroke(path, with: .color(.black.opacity(opacity)),
                       style: StrokeStyle(lineWidth: 18, lineCap: .round))
    }

    private func waves(in context: GraphicsContext, time: Double, delay: Double, left: Bool) {
        guard time >= delay else { return }
        let phase = (time - delay).truncatingRemainder(dividingBy: 4.8) / 4.8
        let dotAlpha = pulse(phase, start: 0.14, peak: 0.18)
        let smallAlpha = pulse(phase, start: 0.23, peak: 0.28)
        let largeAlpha = pulse(phase, start: 0.32, peak: 0.37)
        let x = left ? 462.0 : 562.0
        context.fill(Path(ellipseIn: CGRect(x: x - 10, y: 600, width: 20, height: 20)),
                     with: .color(.white.opacity(dotAlpha)))
        for (radius, alpha) in [(30.0, smallAlpha), (62.0, largeAlpha)] {
            let center = CGPoint(x: x, y: 610)
            var path = Path()
            if left {
                path.addArc(center: center, radius: radius, startAngle: .degrees(-50),
                            endAngle: .degrees(50), clockwise: false)
            } else {
                path.addArc(center: center, radius: radius, startAngle: .degrees(130),
                            endAngle: .degrees(230), clockwise: false)
            }
            context.stroke(path, with: .color(.white.opacity(alpha)),
                           style: StrokeStyle(lineWidth: 14, lineCap: .round))
        }
    }

    private func pulse(_ phase: Double, start: Double, peak: Double) -> Double {
        if phase < start || phase >= 0.48 { return 0 }
        if phase < peak { return (phase - start) / (peak - start) }
        if phase < 0.40 { return 1 }
        return (0.48 - phase) / 0.08
    }
}
