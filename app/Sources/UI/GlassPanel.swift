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
                    .map { NSString.path(withComponents: Array(components[...$0])) }
                helperIcon = appIcon(app ?? path)
            }
        }
        func encoded<T: Encodable>(_ reading: T?) -> Any {
            guard let reading, let data = try? JSONEncoder().encode(reading),
                  let object = try? JSONSerialization.jsonObject(with: data) else { return NSNull() }
            return object
        }
        let snapshot: [String: Any] = [
            "preferences": preferences, "hasCredentials": monitor.hasCredentials, "health": monitor.health.rawValue,
            "theme": theme, "language": language, "saving": monitor.saving,
            "traffic": encoded(monitor.traffic), "portalStats": encoded(monitor.portalStats),
            "publicAddress": monitor.publicAddress as Any? ?? NSNull(),
            "pingMilliseconds": monitor.pingMilliseconds as Any? ?? NSNull(),
            "happIcon": happIcon, "helperIcon": helperIcon,
            "login": monitor.loginStatus == .enabled ? "enabled" : monitor.loginStatus == .requiresApproval ? "approval" : "disabled"
        ]
        Task { @MainActor in
            _ = try? await webView.callAsyncJavaScript("window.hotspotUpdate?.(snapshot)",
                arguments: ["snapshot": snapshot], in: nil, contentWorld: .page)
        }
    }

    func verify() async throws {
        guard let web = webView else { throw CocoaError(.fileReadUnknown) }
        clipboard.clearContents()
        clipboard.setString("preview-password", forType: .string)
        defer { clipboard.clearContents() }
        for _ in 0..<60 {
            if ready, let label = try? await web.evaluateJavaScript("document.querySelector('.connection-main strong')?.textContent") as? String,
               label == "متصل" { break }
            try await Task.sleep(for: .milliseconds(100))
        }
        let check = """
            const find = label => Array.from(document.querySelectorAll('button')).find(node => node.textContent.trim() === label);
            const settle = () => new Promise(resolve => setTimeout(resolve, 250));
            const selected = label => find(label)?.getAttribute('aria-checked') === 'true';
            if (!selected('وضعیت') || find('وضعیت').offsetLeft <= find('تنظیمات').offsetLeft) return 'RTL order';
            if (document.querySelectorAll('.traffic-meter').length !== 2 || document.querySelector('.connected-since')?.textContent === '—') return 'Persian traffic';
            find('تنظیمات').click();
            await settle();
            if (!selected('تنظیمات') || !document.querySelector('[aria-label="ساعت بازنشانی"]')) return 'Persian settings';
            find('تاریک').click();
            await settle();
            if (document.querySelector('main')?.dataset.theme !== 'dark' || !selected('تاریک')) return 'Dark theme';
            find('English').click();
            await settle();
            if (document.documentElement.dir !== 'ltr' || !selected('Settings') || !document.querySelector('[aria-label="Reset time"]')) return 'English settings';
            if (find('Save settings')) return 'Manual save remains';
            const vpn = Array.from(document.querySelectorAll('summary')).find(node => node.textContent === 'VPN');
            vpn.click();
            await settle();
            if (!vpn.parentElement.querySelector('.vpn-icons svg')) return 'VPN icon';
            vpn.click();
            const account = Array.from(document.querySelectorAll('summary')).find(node => node.textContent.startsWith('University account'));
            account.click();
            await settle();
            const field = document.querySelector('[aria-label="Password"]');
            if (field.type !== 'password' || field.value !== 'saved-preview-password') return 'Load masked saved password';
