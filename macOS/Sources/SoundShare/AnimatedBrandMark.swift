import AppKit
import SwiftUI
import WebKit

/// Renders the supplied animated SVG in the two places with enough space to see it.
struct AnimatedBrandMark: NSViewRepresentable {
    func makeNSView(context: Context) -> WKWebView {
        let webView = WKWebView(frame: .zero)
        webView.underPageBackgroundColor = .clear
        if let url = Bundle.main.url(forResource: "soundshare-animated", withExtension: "svg"),
           let svg = try? String(contentsOf: url, encoding: .utf8) {
            let html = "<html><head><meta name='viewport' content='width=device-width,initial-scale=1'><style>html,body{margin:0;background:transparent;overflow:hidden}svg{display:block;width:100%;height:100%}</style></head><body>\(svg)</body></html>"
            webView.loadHTMLString(html, baseURL: nil)
        }
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {}
}
