import AppKit
import XCTest
@testable import ShareSound

final class PopupTests: XCTestCase {
    @MainActor func testCornerMaskSurvivesResizingAndReattachment() async throws {
        _ = NSApplication.shared
        let marker = PopupWindowCorners.CornerView()
        for height in [230, 310] {
            let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 315, height: height),
                                styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
            let content = try XCTUnwrap(panel.contentView)
            content.addSubview(marker)
            let frame = try XCTUnwrap(content.superview)
            let layers = try [content, frame].map { try XCTUnwrap($0.layer) }
            XCTAssertFalse(panel.isOpaque)
            for layer in layers {
                XCTAssertGreaterThan(layer.cornerRadius, 0)
                layer.cornerRadius = 0
                layer.masksToBounds = false
            }
            panel.setContentSize(NSSize(width: 315, height: height + 80))
            NotificationCenter.default.post(name: NSWindow.didResizeNotification, object: panel)
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
            for layer in layers {
                XCTAssertTrue(layer.masksToBounds)
                XCTAssertGreaterThan(layer.cornerRadius, 0)
            }
            marker.removeFromSuperview()
        }
    }
}
