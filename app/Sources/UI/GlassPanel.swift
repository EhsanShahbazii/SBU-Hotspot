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
        web.wantsLayer = true
        web.layer?.cornerRadius = radius
        web.layer?.cornerCurve = .continuous
        web.layer?.masksToBounds = true
        if #available(macOS 26, *) {
            let glass = NSGlassEffectView(frame: web.frame)
            glass.style = .regular
            glass.cornerRadius = radius
            glass.wantsLayer = true
            glass.layer?.cornerRadius = radius
            glass.layer?.cornerCurve = .continuous
            glass.layer?.masksToBounds = true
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
            const shortcut = key => field.dispatchEvent(new KeyboardEvent('keydown', {key, metaKey: true, bubbles: true, cancelable: true}));
            field.focus();
            field.select();
            shortcut('v');
            await settle();
            if (field.type !== 'password' || field.value !== 'preview-password') return 'Paste into masked password';
            document.querySelector('[aria-label="Show password"]').click();
            await settle();
            if (field.type !== 'text' || field.value !== 'preview-password') return 'Show password';
            field.focus();
            field.setSelectionRange(0, 7);
            shortcut('c');
            await settle();
            field.select();
            shortcut('v');
            await settle();
            if (field.value !== 'preview') return 'Copy selected password';
            document.querySelector('[aria-label="Hide password"]').click();
            await settle();
            if (field.type !== 'password') return 'Hide password';
            find('Save account').click();
            await settle();
            if (field.value !== 'preview' || field.type !== 'password' || document.querySelector('.settings > small')) return 'Quiet account save';
            account.click();
            await settle();
            if (field.value !== '') return 'Clear closed password field';
            account.click();
            await settle();
            if (field.value !== 'preview' || field.type !== 'password') return 'Reload edited password';
            document.querySelector('[aria-label="Nightly reset"]').click();
            await settle();
            if (document.querySelector('[aria-label="Reset time"]')) return 'Nightly reset was not saved';
            if (find('Status').offsetLeft >= find('Settings').offsetLeft) return 'LTR order';
            find('Status').click();
            await settle();
            if (!selected('Status') || document.querySelector('.connection-main strong')?.textContent !== 'Connected') return 'English status';
            if (document.querySelector('.signal')?.dataset.health !== 'online') return 'Online indicator';
            const totals = [...document.querySelectorAll('.traffic-total')].map(node => node.textContent);
            if (document.querySelector('.traffic-speed')?.textContent !== '238 kB/s' || totals.join('|') !== '186.2 MiB|14.9 MiB') return 'English traffic';
            if (!document.querySelector('.connected-duration')?.textContent.includes('53 minutes')) return 'Connection duration';
            if (document.querySelector('.connected-separator')?.textContent !== '-') return 'Connection separator';
            if (document.querySelector('.connection-address small')?.textContent !== 'Public IP' || document.querySelector('.connection-address bdi')?.textContent !== '198.51.100.20') return 'Cached public IP';
            if (document.querySelector('.connection-ping bdi')?.textContent !== '42 ms') return 'Ping';
            document.querySelector('.copy-address').click();
            await settle();
            window.hotspotDismiss();
            window.hotspotShow();
            await settle();
            if (document.querySelector('.connection-address bdi')?.textContent !== '198.51.100.20') return 'IP after reopening';
            document.querySelector('[aria-label="Auto monitor"]').click();
            await settle();
            if (document.querySelector('.signal')?.dataset.health !== 'paused') return 'Paused indicator';
            if (document.querySelector('.traffic-speed')?.textContent !== '—') return 'Paused traffic';
            if (document.documentElement.scrollWidth > innerWidth || getComputedStyle(document.documentElement).scrollbarWidth !== 'none') return 'Scrollbars';
            return 'passed';
            """
        let result = try await web.callAsyncJavaScript(check, arguments: [:], in: nil, contentWorld: .page)
        guard result as? String == "passed" else {
            throw NSError(domain: "Panel check", code: 1, userInfo: [NSLocalizedDescriptionKey: String(describing: result)])
        }
        guard clipboard.string(forType: .string) == "198.51.100.20" else {
            throw NSError(domain: "Panel check", code: 3, userInfo: [NSLocalizedDescriptionKey: "Copy IP"])
        }
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame,
              message.frameInfo.request.url?.standardizedFileURL == document.standardizedFileURL,
              let body = message.body as? [String: Any], let action = body["action"] as? String else { return }
        switch action {
        case "ready": ready = true; publish()
        case "resize":
            if let height = body["height"] as? Int, (60...1500).contains(height) {
                let limit = Int((view.window?.screen ?? NSScreen.main)?.visibleFrame.height ?? 650) - 35
                let next = NSSize(width: 340, height: min(height, limit, 570))
                resize?(next)
            }
        case "toggle": monitor.toggleMonitoring()
        case "language":
            if let value = body["value"] as? String, ["fa", "en"].contains(value) {
                language = value
                if !monitor.preview { UserDefaults.standard.set(value, forKey: "panel-language") }
                languageChanged?(value)
                publish()
            }
        case "theme":
            if let value = body["value"] as? String, ["system", "light", "dark"].contains(value) {
                theme = value
                if !monitor.preview { UserDefaults.standard.set(value, forKey: "panel-theme") }
                applyAppearance()
                publish()
            }
        case "settings":
            var changed = monitor.preferences
            if let nightly = body["nightly"] as? Bool { changed.nightly = nightly }
            if let hour = body["hour"] as? Int, (0...23).contains(hour),
               let minute = body["minute"] as? Int, (0...59).contains(minute) {
                changed.hour = hour
                changed.minute = minute
            }
            if let delay = body["delay"] as? Int, (0...120).contains(delay) { changed.delay = delay }
            if let interval = body["interval"] as? Int, (1...120).contains(interval) { changed.interval = interval }
            if let path = body["vpnHelper"] as? String, path.isEmpty { changed.vpnHelper = "" }
            monitor.savePreferences(changed)
        case "account":
            if let username = body["username"] as? String, let password = body["password"] as? String,
               username.utf8.count <= 512, password.utf8.count <= 4096 {
                monitor.saveAccount(username: username, password: password)
            }
        case "readAccount":
            guard view.window?.isVisible == true, let request = body["request"] as? Int else { return }
            monitor.loadAccount { [weak self] username, password in
                guard let self, self.view.window?.isVisible == true, let webView = self.webView else { return }
                Task { @MainActor in
                    _ = try? await webView.callAsyncJavaScript("window.hotspotFillAccount?.(username, password, request)",
                        arguments: ["username": username, "password": password, "request": request], in: nil, contentWorld: .page)
                }
            }
        case "pastePassword":
            guard let webView, let request = body["request"] as? Int,
                  let value = clipboard.string(forType: .string), value.utf8.count <= 4096 else { return }
            Task { @MainActor in
                _ = try? await webView.callAsyncJavaScript("window.hotspotPastePassword?.(value, request)",
                    arguments: ["value": value, "request": request], in: nil, contentWorld: .page)
            }
        case "copyPassword":
            guard let value = body["value"] as? String, !value.isEmpty, value.utf8.count <= 4096 else { return }
            clipboard.clearContents()
            clipboard.setString(value, forType: .string)
        case "copyAddress":
            guard let value = body["value"] as? String, validIPAddress(value) != nil,
                  value == (monitor.publicAddress ?? monitor.portalStats?.address) else { return }
            clipboard.clearContents()
            clipboard.setString(value, forType: .string)
        case "login":
            if let value = body["value"] as? Bool { monitor.changeLogin(enabled: value) }
        case "loginSettings": monitor.showLoginSettings()
        case "chooseHelper":
            chooseHelper()
        default: break
        }
    }

    func verifyHelperPicker() async throws {
        chooseHelper()
        guard let picker = helperPicker else { throw CocoaError(.fileReadUnknown) }
        defer { picker.cancel(nil) }
        for _ in 0..<20 {
            if picker.isKeyWindow, view.window?.level == .normal { return }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw NSError(domain: "Panel check", code: 2, userInfo: [NSLocalizedDescriptionKey: "File picker did not receive focus"])
    }

    private func chooseHelper() {
        guard helperPicker == nil else { return }
        let picker = NSOpenPanel()
        picker.title = "VPN"
        picker.canChooseDirectories = false
        picker.allowsMultipleSelection = false
        picker.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        helperPicker = picker
        pickerChanged?(true)
        NSApp.activate()
        picker.begin { [weak self] result in
            guard let self else { return }
            helperPicker = nil
            pickerChanged?(false)
            if result == .OK, let url = picker.url {
                if (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true,
                   FileManager.default.isExecutableFile(atPath: url.path) {
                    var changed = monitor.preferences
                    changed.vpnHelper = url.path
                    monitor.savePreferences(changed)
                    publish()
                } else { NSSound.beep() }
            }
        }
    }
}
