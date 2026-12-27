import AppKit

@main struct DrawIcon {
    static func main() throws {
        let folder = URL(fileURLWithPath: CommandLine.arguments[1])
        for points in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let size = points * scale
                let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
                    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
                NSGraphicsContext.saveGraphicsState()
                let context = NSGraphicsContext(bitmapImageRep: bitmap)!
                NSGraphicsContext.current = context
                let cg = context.cgContext
                // A small transparent inset leaves room for the macOS icon silhouette.
                cg.translateBy(x: CGFloat(size) * 0.06, y: CGFloat(size) * 0.94)
                cg.scaleBy(x: CGFloat(size) * 0.88 / 1024, y: -CGFloat(size) * 0.88 / 1024)
                SoundShareMark.draw(in: cg, background: true)
                NSGraphicsContext.restoreGraphicsState()
                let suffix = scale == 2 ? "@2x" : ""
                try bitmap.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent("icon_\(points)x\(points)\(suffix).png"))
            }
        }
    }
}
