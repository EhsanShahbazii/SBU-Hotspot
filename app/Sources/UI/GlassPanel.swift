import AppKit
import Combine
import WebKit

@MainActor
final class GlassPanel: NSViewController, WKScriptMessageHandler, WKNavigationDelegate {
    private let monitor: Monitor
    var resize: ((NSSize) -> Void)?
    var languageChanged: ((String) -> Void)?
    var pickerChanged: ((Bool) -> Void)?
    private var helperPicker: NSOpenPanel?
    private let document = Bundle.main.url(forResource: "panel", withExtension: "html")!
    private var subscriptions = Set<AnyCancellable>()
    private var webView: WKWebView?
    private var ready = false
    private var theme = UserDefaults.standard.string(forKey: "panel-theme") ?? "system"
    private var language: String
    private lazy var happIcon = appIcon(NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.happ.www")?.path ?? "/Applications/Happ.app")
    private var helperIconPath: String?
    private var helperIcon = ""
    private lazy var clipboard = monitor.preview ? NSPasteboard.withUniqueName() : NSPasteboard.general

    private func appIcon(_ path: String) -> String {
        guard FileManager.default.fileExists(atPath: path) else { return "" }
        let icon = NSWorkspace.shared.icon(forFile: path)
        let thumbnail = NSImage(size: NSSize(width: 40, height: 40), flipped: false) { rect in
            icon.draw(in: rect)
            return true
        }
        guard let tiff = thumbnail.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return "" }
        return "data:image/png;base64," + png.base64EncodedString()
    }

    init(monitor: Monitor) {
        self.monitor = monitor
        language = !monitor.preview && UserDefaults.standard.string(forKey: "panel-language") == "en" ? "en" : "fa"
        super.init(nibName: nil, bundle: nil)
        monitor.objectWillChange.sink { [weak self] in
            DispatchQueue.main.async { self?.publish() }
        }.store(in: &subscriptions)
    }

    required init?(coder: NSCoder) { nil }

    override func loadView() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.userContentController.add(self, name: "hotspot")
        let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 340, height: 205), configuration: configuration)
        web.setValue(false, forKey: "drawsBackground")
        web.navigationDelegate = self
        web.autoresizingMask = [.width, .height]
        let radius: CGFloat = 22
        if #available(macOS 26, *) {
            let glass = NSGlassEffectView(frame: web.frame)
            glass.style = .regular
            glass.cornerRadius = radius
            glass.contentView = web
            view = glass
        } else {
            view = fallbackGlass(for: web, radius: radius)
        }
        webView = web
        applyAppearance()
        web.loadFileURL(document, allowingReadAccessTo: document.deletingLastPathComponent())
    }

    private func fallbackGlass(for web: WKWebView, radius: CGFloat) -> NSView {
        let maskSide = radius * 2 + 1
        let roundedMask = NSImage(size: NSSize(width: maskSide, height: maskSide), flipped: false) { rect in
            NSColor.white.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        roundedMask.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        roundedMask.resizingMode = .stretch

        let material = NSVisualEffectView(frame: web.frame)
        material.material = .hudWindow
        material.blendingMode = .behindWindow
        material.state = .active
        material.maskImage = roundedMask
        material.wantsLayer = true
        material.layer?.cornerRadius = radius
        material.layer?.masksToBounds = true
        material.addSubview(web)
        return material
    }

    func dismiss() {
        webView?.evaluateJavaScript("window.hotspotDismiss?.()")
    }

    func reveal() {
        webView?.evaluateJavaScript("window.hotspotShow?.()")
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        decisionHandler(navigationAction.targetFrame?.isMainFrame == true &&
                        navigationAction.request.url?.standardizedFileURL == document.standardizedFileURL ? .allow : .cancel)
    }

    private func applyAppearance() {
        view.appearance = theme == "dark" ? NSAppearance(named: .darkAqua) :
            theme == "light" ? NSAppearance(named: .aqua) : nil
        view.window?.appearance = view.appearance
    }

    private func publish() {
        guard ready, let webView,
              let preferences = try? JSONSerialization.jsonObject(with: JSONEncoder().encode(monitor.preferences)) else { return }
        let path = monitor.preferences.vpnHelper
        if helperIconPath != path {
            helperIconPath = path
            helperIcon = ""
            if !path.isEmpty {
                let components = URL(fileURLWithPath: path).pathComponents
                let app = components.lastIndex(where: { $0.lowercased().hasSuffix(".app") })
