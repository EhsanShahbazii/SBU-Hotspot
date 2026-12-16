import AppKit
import Combine
import WebKit

@MainActor
final class GlassPanel: NSViewController, WKScriptMessageHandler, WKNavigationDelegate {
    private let monitor: Monitor
    private let consumption: ConsumptionService
    var resize: ((NSSize) -> Void)?
    var languageChanged: ((String) -> Void)?
    var pickerChanged: ((Bool) -> Void)?
    private var helperPicker: NSOpenPanel?
    private let document = Bundle.main.url(forResource: "panel", withExtension: "html")!
    private var subscriptions = Set<AnyCancellable>()
    private var webView: WKWebView?
    private var ready = false
    private var assistantTask: Task<Void, Never>?
    private var assistantQuery: UsageAssistant.Query?
    private var avalaiKeyStatus = "unknown"
    private var avalaiKeyRevision = 0
    private var avalaiKeyWrite: Task<Void, Never>?
    private var previewAvalaiKey = "saved-preview-key"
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

    init(monitor: Monitor, consumption: ConsumptionService) {
        self.monitor = monitor
        self.consumption = consumption
        language = !monitor.preview && UserDefaults.standard.string(forKey: "panel-language") == "en" ? "en" : "fa"
        super.init(nibName: nil, bundle: nil)
        monitor.objectWillChange.sink { [weak self] in
            DispatchQueue.main.async { self?.publish() }
        }.store(in: &subscriptions)
        consumption.objectWillChange.sink { [weak self] in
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
            "avalaiKeyStatus": avalaiKeyStatus,
            "traffic": encoded(monitor.traffic), "portalStats": encoded(monitor.portalStats),
            "publicAddress": monitor.publicAddress as Any? ?? NSNull(),
            "pingMilliseconds": monitor.pingMilliseconds as Any? ?? NSNull(),
            "happIcon": happIcon, "helperIcon": helperIcon,
            "consumption": encoded(consumption.snapshot()),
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
            const head = document.querySelector('header');
            const headContent = Math.max(
                document.querySelector('.identity').getBoundingClientRect().width,
                document.querySelector('.tabs').getBoundingClientRect().width
            );
            if (headContent > head.clientWidth + 1) return 'Header overflow ' + headContent + '/' + head.clientWidth;
            if (document.querySelectorAll('.traffic-meter').length !== 2 || document.querySelector('.connected-since')?.textContent === '—') return 'Persian traffic';
            if (getComputedStyle(document.querySelector('.connection')).borderBlockStartWidth !== '1px') return 'Status section divider';
            find('مصرف').click();
            await settle();
            if (document.querySelectorAll('.c-credit-value')[1]?.textContent !== '۱۰٬۷۷۲ مگابایت') return 'Persian recharge balance';
            if (document.querySelector('.c-session-device')?.textContent !== 'این مک') return 'Persian current device';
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
            const disclosure = title => Array.from(document.querySelectorAll('.settings-disclosure-trigger')).find(node => node.textContent.startsWith(title));
            const disclosurePanel = trigger => document.getElementById(trigger.getAttribute('aria-controls'));
            const vpn = disclosure('VPN');
            if (!disclosurePanel(vpn).inert || disclosurePanel(vpn).offsetHeight !== 0) return 'Closed VPN disclosure';
            vpn.click();
            await settle();
            if (!vpn.parentElement.querySelector('.vpn-icons svg') || disclosurePanel(vpn).inert || disclosurePanel(vpn).offsetHeight === 0) return 'Open VPN disclosure';
            vpn.click();
            const account = disclosure('University account');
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
            if (find('Save account') || find('Save API key')) return 'Manual credential save buttons';
            account.click();
            await settle();
            if (field.value !== '' || !disclosurePanel(account).inert || disclosurePanel(account).offsetHeight !== 0) return 'Clear closed password field';
            account.click();
            await settle();
            if (field.value !== 'preview' || field.type !== 'password') return 'Account autosave after closing';
            const keySummary = disclosure('Assistant API key');
            keySummary.click();
            await settle();
            const keyField = document.querySelector('.avalai-key-form input');
            if (keyField.type !== 'password' || keyField.value !== 'saved-preview-key') return 'Load masked API key on open';
            if (document.querySelector('[aria-label="Paste API key"], [aria-label="Paste password"]')) return 'Paste buttons remain';
            document.querySelector('[aria-label="Show API key"]').click();
            await settle();
            if (keyField.type !== 'text' || keyField.value !== 'saved-preview-key') return 'Reveal the loaded API key';
            if (keySummary.textContent !== 'Assistant API key · Saved') return 'Saved API key status';
            document.querySelector('[aria-label="Hide API key"]').click();
            Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(keyField, 'edited-preview-key');
            keyField.dispatchEvent(new Event('input', {bubbles: true}));
            await settle();
            if (keyField.value !== 'edited-preview-key') return 'API key edit';
            keySummary.click();
            await settle();
            if (keyField.value || !keySummary.textContent.endsWith('Saved') || !disclosurePanel(keySummary).inert || disclosurePanel(keySummary).offsetHeight !== 0) return 'API key autosave after closing';
            keySummary.click();
            await settle();
            if (keyField.value !== 'edited-preview-key' || keyField.type !== 'password') return 'Load edited API key masked on reopen';
            document.querySelector('[aria-label="Show API key"]').click();
            await settle();
            if (keyField.value !== 'edited-preview-key' || keyField.type !== 'text') return 'Reveal edited API key';
            keySummary.click();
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
            find('Usage').click();
            await settle();
            if (!selected('Usage')) return 'Usage tab';
            const credits = [...document.querySelectorAll('.c-credit-value')].map(node => node.textContent);
            if (credits.join('|') !== '14.7 MB|10,772 MB') return 'Credit values: ' + credits.join('|');
            const cards = () => [...document.querySelectorAll('.c-session')];
            const trigger = card => card.querySelector('.c-session-card');
            const active = card => trigger(card).getAttribute('aria-expanded') === 'true';
            const actions = card => card.querySelector('.c-session-actions');
            if (cards().length !== 2 || cards().some(card => !actions(card).inert)) return 'Collapsed session cards';
            const [first, second] = cards();
            if (first.querySelector('.c-session-device')?.textContent !== 'This Mac' ||
                second.querySelector('.c-session-device')) return 'Current session identity';
            const firstAddress = first.querySelector('bdi').textContent;
            trigger(first).click();
            await settle();
            if (!active(first) || active(second) || actions(first).inert ||
                getComputedStyle(first.querySelector('.c-session-main')).filter === 'none') return 'Session card reveal';
            trigger(second).click();
            await settle();
            if (active(first) || !active(second)) return 'Session card switch';
            second.querySelector('.c-session-back').click();
            await settle();
            if (active(second) || !actions(second).inert || cards().length !== 2) return 'Session card back';
            trigger(second).click();
            await settle();
            trigger(second).click();
            await settle();
            if (active(second)) return 'Session card toggle';
            trigger(second).click();
            await settle();
            actions(second).querySelector('button').click();
            await settle();
            if (cards().length !== 1 || cards()[0].querySelector('bdi').textContent !== firstAddress) return 'Targeted preview disconnect';
            if (find('All reports') || find('Refresh') || document.querySelector('.c-history-row')) return 'Extra usage controls';
            const bars = document.querySelectorAll('.c-hourly-bar');
            if (bars.length !== 24 || !document.querySelector('.c-hourly-meta')) return 'Hourly usage section';
            find('Assistant').click();
            await settle();
            if (!selected('Assistant')) return 'Assistant tab';
            Array.from(document.querySelectorAll('.c-assistant-prompt')).find(node => node.textContent.includes('How much did I download last week?')).click();
            await new Promise(resolve => setTimeout(resolve, 50));
            if (document.querySelectorAll('.c-assistant-wait[role="status"] .c-assistant-dots i').length !== 3) return 'Assistant waiting indicator';
            await new Promise(resolve => setTimeout(resolve, 500));
            const log = document.querySelector('.c-assistant-log');
            if (log.dataset.overflow !== 'false' || getComputedStyle(log).scrollbarWidth !== 'none') return 'Scrollbar visible on short chat';
            const answerBubble = log.querySelector('[data-role="assistant"]');
            const reply = answerBubble?.textContent;
            if (!reply?.includes('Total usage: 785.62 MB') || !reply.includes('Based on') && !reply.includes('Grouped by session start')) return 'Assistant local data';
            if (!answerBubble.querySelector('strong') || !answerBubble.querySelector('li') || log.querySelector('.c-assistant-wait')) return 'Assistant rendered Markdown';
            const bubblesAligned = () => {
                const logRect = log.getBoundingClientRect();
                const userRect = log.querySelector('[data-role="user"]').getBoundingClientRect();
                const answerRect = answerBubble.getBoundingClientRect();
                return Math.abs(userRect.right - logRect.right) < 1 && Math.abs(answerRect.left - logRect.left) < 1;
            };
            if (!bubblesAligned()) return 'Assistant English alignment';
            document.documentElement.dir = 'rtl';
            if (!bubblesAligned()) return 'Assistant Persian alignment';
            document.documentElement.dir = 'ltr';
            const form = document.querySelector('.c-assistant-form');
            const question = form.querySelector('input');
            for (const text of ['How much did I use yesterday?', 'What about upload?']) {
                Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set.call(question, text);
                question.dispatchEvent(new Event('input', {bubbles: true}));
                form.requestSubmit();
                await new Promise(resolve => setTimeout(resolve, 550));
            }
            if (getComputedStyle(log).overflowY !== 'auto' || log.dataset.overflow !== 'true' || log.scrollHeight <= log.clientHeight) return 'Assistant log does not scroll';
            if (log.scrollHeight - log.clientHeight - log.scrollTop > 2) return 'Assistant did not follow newest reply';
            const composerTop = form.getBoundingClientRect().top;
            log.scrollTop = 0;
            if (log.scrollTop !== 0 || form.getBoundingClientRect().top !== composerTop) return 'Assistant composer moved with the log';
            if (getComputedStyle(document.documentElement).overflowY !== 'hidden') return 'Panel vertical scrolling enabled';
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
            if let height = body["height"] as? Int, height >= 60 {
                resize?(NSSize(width: 340, height: height))
            }
        case "toggle": monitor.toggleMonitoring()
        case "consumptionRefresh": consumption.refresh()
        case "consumptionRefreshIfNeeded": consumption.refreshIfNeeded()
        case "assistantReset":
            assistantTask?.cancel()
            assistantTask = nil
            assistantQuery = nil
        case "assistantAsk":
            guard let webView, let request = body["request"] as? String, request.utf8.count <= 80,
                  let question = body["question"] as? String, (1...2000).contains(question.utf8.count) else { return }
            assistantTask?.cancel()
            assistantTask = Task { [weak self, weak webView] in
                guard let self else { return }
                let persian = language != "en"
                let answer: String
                do {
                    let query: UsageAssistant.Query
                    if monitor.preview {
                        query = .init(metric: .usage, from: "2026-12-16", through: "2026-12-16")
                    } else {
                        query = try await UsageAssistant.interpret(question, previous: assistantQuery)
                    }
                    try Task.checkCancellation()
                    if query.metric != .unsupported && query.metric != .help { assistantQuery = query }
                    answer = consumption.answer(query, persian: persian)
                } catch {
                    switch error as? UsageAssistant.Failure {
                    case .missingKey: answer = persian ? "کلید API دستیار را در تنظیمات برنامه وارد کن." : "Enter the assistant API key in the app settings."
                    case .invalidKey: answer = persian ? "AvalAI کلید را نپذیرفت." : "AvalAI rejected the API key."
                    case .invalidResponse: answer = persian ? "بازه یا نوع گزارش روشن نبود. لطفاً سؤال را دقیق‌تر بپرس." : "Try making the date range or report type more specific."
                    default: answer = persian ? "AvalAI پاسخ نداد. دوباره تلاش کن." : "AvalAI did not respond. Please try again."
                    }
                }
                guard !Task.isCancelled, let webView else { return }
                _ = try? await webView.callAsyncJavaScript("window.hotspotAssistant?.(request, answer)",
                    arguments: ["request": request, "answer": answer], in: nil, contentWorld: .page)
            }
        case "consumptionReport":
            guard let webView, let request = body["request"] as? Int,
                  let credit = body["credit"] as? Bool, let page = body["page"] as? Int,
                  let from = body["from"] as? String, let through = body["through"] as? String,
                  [from, through].allSatisfy({ $0.isEmpty || $0.wholeMatch(of: #/[0-9]{4}-[0-9]{2}-[0-9]{2}/#) != nil }),
                  let result = try? JSONSerialization.jsonObject(with: JSONEncoder().encode(
                    consumption.reportPage(credit: credit, from: from, through: through, page: page)
                  )) else { return }
            Task { @MainActor in
                _ = try? await webView.callAsyncJavaScript("window.hotspotReport?.(request, result)",
                    arguments: ["request": request, "result": result], in: nil, contentWorld: .page)
            }
        case "disconnect":
            if let sessionId = body["sessionId"] as? String, sessionId.utf8.count <= 512 {
                consumption.disconnect(sessionId: sessionId)
            }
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
        case "readAvalaiKey":
            guard view.window?.isVisible == true, let request = body["request"] as? Int else { return }
            let revision = avalaiKeyRevision
            Task { [weak self, weak webView] in
                guard let self else { return }
                await avalaiKeyWrite?.value
                let stored = monitor.preview
                    ? (status: previewAvalaiKey.isEmpty ? "missing" : "saved", key: previewAvalaiKey)
                    : await Task.detached { UsageAssistant.savedKey() }.value
                guard avalaiKeyRevision == revision, view.window?.isVisible == true, let webView else { return }
                avalaiKeyStatus = stored.status
                publish()
                _ = try? await webView.callAsyncJavaScript("window.hotspotFillAvalaiKey?.(value, request)",
                    arguments: ["value": stored.key, "request": request], in: nil, contentWorld: .page)
            }
        case "saveAvalaiKey":
            guard let value = body["value"] as? String else { return }
            avalaiKeyRevision += 1
            let key = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard key.utf8.count <= 4096, !key.contains(where: { $0.isWhitespace }) else {
                avalaiKeyStatus = "invalid"
                publish()
                return
            }
            avalaiKeyStatus = "saving"
            publish()
            let previous = avalaiKeyWrite
            let revision = avalaiKeyRevision
            avalaiKeyWrite = Task { [weak self] in
                await previous?.value
                guard let self else { return }
                if monitor.preview { previewAvalaiKey = key }
                let saved = monitor.preview ? true : await Task.detached { UsageAssistant.saveKey(key) }.value
                guard avalaiKeyRevision == revision else { return }
                avalaiKeyWrite = nil
                avalaiKeyStatus = saved ? (key.isEmpty ? "missing" : "saved") : "failed"
                publish()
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
        case "pastePassword", "pasteAvalaiKey":
            guard let webView, let request = body["request"] as? Int,
                  let value = clipboard.string(forType: .string), value.utf8.count <= 4096 else { return }
            let callback = action == "pasteAvalaiKey" ? "hotspotPasteAvalaiKey" : "hotspotPastePassword"
            Task { @MainActor in
                _ = try? await webView.callAsyncJavaScript("window.\(callback)?.(value, request)",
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
