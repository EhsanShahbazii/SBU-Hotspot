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
