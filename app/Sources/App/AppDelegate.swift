import AppKit
import QuartzCore
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let preview = CommandLine.arguments.contains("--preview") &&
        (CommandLine.arguments.contains("--verify-panel") || CommandLine.arguments.contains("--verify-reports"))
    lazy var monitor = Monitor(preview: preview)
    lazy var consumption = ConsumptionService(monitor: monitor)
    private var statusItem: NSStatusItem?
    private var popup: AnchoredWindow?
    private var panelSize = NSSize(width: 340, height: 205)
    private var localMonitor: Any?
    private var globalMonitor: Any?
    private var panelOpen = false
    private var choosingHelper = false
    private var animationGeneration = 0
    private var language = "fa"

    private func localized(_ persian: String, _ english: String) -> String {
        language == "en" ? english : persian
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if CommandLine.arguments.contains("--preview"), !preview {
            fputs("Preview requires --verify-panel or --verify-reports. Launch without --preview for live data.\n", stderr)
            exit(2)
        }
        if CommandLine.arguments.contains("--verify-avalai") {
            Task { await verifyAvalai() }
            return
        }
        if CommandLine.arguments.contains("--consumption-test") {
            Task { @MainActor in
                _ = consumption
                monitor.hasCredentials = true
                for _ in 0..<360 {
                    try? await Task.sleep(for: .milliseconds(250))
                    if !consumption.loading && (consumption.lastUpdated != nil || consumption.errorMessage != nil) { break }
                }
                let credit = consumption.credit.map { String(format: "%.2f", $0) } ?? "nil"
                let recharge = consumption.rechargeDeposit.map { String(format: "%.2f", $0) } ?? "nil"
                let currentDeviceMatched = consumption.snapshot().currentDeviceSessionId != nil
                let hourly = consumption.recentHourlyUsage(hours: 24)
                let hourlyTotal = hourly.reduce(0) { $0 + $1.bytesIn + $1.bytesOut }
                let busiest = hourly.max { ($0.bytesIn + $0.bytesOut) < ($1.bytesIn + $1.bytesOut) }
                let logged = consumption.connections.filter(\.successful)
                    .reduce(0) { $0 + $1.bytesIn + $1.bytesOut }
                print("CONSUMPTION_TEST credit=\(credit) recharge=\(recharge) sessions=\(consumption.sessions.count) currentDeviceMatched=\(currentDeviceMatched) connections=\(consumption.connections.count) changes=\(consumption.creditChanges.count) hourly24=\(Int(hourlyTotal / 1_000_000))MB peak=\(busiest?.label ?? "none") loggedTotal=\(Int(logged / 1_000_000))MB error=\(consumption.errorMessage ?? "none")")
                let probe = consumption.answer(.init(metric: .usage, from: nil, through: nil,
                                                     lastHours: 12, averagePerHour: true), persian: true)
                print("ASSISTANT_HOURLY " + probe.replacingOccurrences(of: "\n", with: " | "))
                exit(consumption.lastUpdated != nil && !consumption.loading && consumption.errorMessage == nil ? 0 : 1)
            }
            return
        }
        NSApp.setActivationPolicy(.accessory)
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem?.button?.target = self
        statusItem?.button?.action = #selector(statusClicked)
        statusItem?.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        setStatusLanguage(preview ? "fa" : UserDefaults.standard.string(forKey: "panel-language") ?? "fa")
        setStatusIcon(.idle)
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { [weak self] event in
            guard let self, !self.choosingHelper, let popup = self.popup, popup.isVisible else { return event }
            if event.type == .keyDown {
                guard event.window == popup, event.keyCode == 53 else { return event }
                self.closePanel()
                return nil
            }
            if event.window != popup &&
                event.window != self.statusItem?.button?.window { self.closePanel() }
            return event
        }
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, !self.choosingHelper else { return }
                self.closePanel()
            }
        }
        monitor.statusChanged = { [weak self] state in self?.setStatusIcon(state) }
        let isLoginLaunch = NSAppleEventManager.shared().currentAppleEvent?
            .paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        monitor.boot()
        if CommandLine.arguments.contains("--show") || preview || (isLoginLaunch == false && !UserDefaults.standard.bool(forKey: "seen-window")) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in self?.showPanel() }
        }
    }

    private func verifyAvalai() async {
        do {
            let query = try await UsageAssistant.interpret(
                "از ۲۰۲۶-۱۲-۰۱ تا ۲۰۲۶-۱۲-۰۹ چقدر دانلود کردم؟", previous: nil)
            guard query.metric == .download, query.from == "2026-12-01", query.through == "2026-12-09" else {
                fputs("Date-range mismatch: \(query)\n", stderr)
                throw UsageAssistant.Failure.invalidResponse
            }
            let followup = try await UsageAssistant.interpret("آپلود توی همین بازه چی؟", previous: query)
            guard followup.metric == .upload, followup.from == query.from, followup.through == query.through else {
                fputs("Follow-up mismatch: \(followup)\n", stderr)
                throw UsageAssistant.Failure.invalidResponse
            }
            let hourly = try await UsageAssistant.interpret(
                "الان ۱۲ ساعت اخیر میانگین چقدر مصرف داشتم؟", previous: query)
            guard hourly.metric == .usage, hourly.lastHours == 12, hourly.averagePerHour == true,
                  hourly.from == nil, hourly.through == nil else {
                fputs("Hourly average mismatch: \(hourly)\n", stderr)
                throw UsageAssistant.Failure.invalidResponse
            }
            print("AvalAI date range, follow-up, and 12-hour average checks passed.")
            exit(0)
        } catch {
            fputs("AvalAI verification failed: \(error)\n", stderr)
            exit(1)
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) { monitor.refreshLoginStatus() }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPanel()
        return true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        monitor.shutdown { DispatchQueue.main.async { sender.reply(toApplicationShouldTerminate: true) } }
        return .terminateLater
    }

    private func setStatusIcon(_ state: Monitor.Health) {
        let image = NSImage(systemSymbolName: state.symbol, accessibilityDescription: nil)
        image?.isTemplate = true
        statusItem?.button?.image = image
    }

    private func setStatusLanguage(_ language: String) {
        self.language = language
        let title = language == "en" ? AppIdentity.englishName : AppIdentity.persianName
        statusItem?.button?.toolTip = title
        statusItem?.button?.setAccessibilityLabel(title)
    }

    @objc private func statusClicked(_ sender: NSStatusBarButton) {
        guard !choosingHelper else { return }
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            closePanel()
            guard let bar = sender.window else { return }
            let anchor = bar.convertToScreen(sender.convert(sender.bounds, to: nil))
            let bottom = min(anchor.minY, bar.screen?.visibleFrame.maxY ?? anchor.minY)
            makeStatusMenu().popUp(positioning: nil, at: NSPoint(x: anchor.minX, y: bottom - 2), in: nil)
        } else { togglePanel() }
    }

    private func makeStatusMenu() -> NSMenu {
        let menu = NSMenu()
        for (title, selector) in [
            (localized("باز کردن", "Open"), #selector(openFromMenu)),
            (localized("درباره", "About"), #selector(showAbout)),
            (localized("خروج", "Quit"), #selector(quitFromMenu)),
            (localized("حذف برنامه", "Uninstall"), #selector(removeApp))
        ] {
            if selector == #selector(quitFromMenu) { menu.addItem(.separator()) }
            let item = NSMenuItem(title: title, action: selector, keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        }
        return menu
    }

    @objc private func openFromMenu() { showPanel() }

    @objc private func quitFromMenu() { NSApp.terminate(nil) }

    @objc private func showAbout() {
        let alert = NSAlert()
        alert.messageText = localized(AppIdentity.persianName, AppIdentity.englishName)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        alert.informativeText = localized(
            "اتصال خودکار به اینترنت دانشگاه شهید بهشتی.\n\nتوسعه‌دهنده: احسان شهبازی\nنسخهٔ \(version)",
            "Automatic sign-in to the Shahid Beheshti University network.\n\nDeveloper: Ehsan Shahbazi\nVersion \(version)")
        alert.addButton(withTitle: localized("بستن", "Close"))
        alert.addButton(withTitle: localized("وب‌سایت توسعه‌دهنده", "Developer website"))
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertSecondButtonReturn,
           let website = URL(string: "https://ehsanshahbazi.ir") {
            NSWorkspace.shared.open(website)
        }
    }

    @objc private func removeApp() {
        let app = Bundle.main.bundleURL.standardizedFileURL
        let allowedDirectories = [URL(fileURLWithPath: "/Applications", isDirectory: true),
                                  FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)]
        guard !preview, app.pathExtension == "app",
              allowedDirectories.contains(where: { $0.resolvingSymlinksInPath().path == app.deletingLastPathComponent().resolvingSymlinksInPath().path }),
              (try? app.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == false else { return }
        let alert = NSAlert()
        alert.messageText = localized("برنامه به سطل زباله منتقل شود؟", "Move this app to Trash?")
        alert.informativeText = localized("پایش و اجرای خودکار متوقف می‌شوند. حساب و تنظیمات باقی می‌مانند.",
                                        "Monitoring and launch at login stop. Your account and preferences are kept.")
        alert.addButton(withTitle: localized("انصراف", "Cancel"))
        alert.addButton(withTitle: localized("انتقال به سطل زباله", "Move to Trash")).hasDestructiveAction = true
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        monitor.shutdown { [weak self] in
            guard let self else { return }
            let service = SMAppService.mainApp
            let wasRegistered = service.status == .enabled || service.status == .requiresApproval
            do {
                if wasRegistered { try service.unregister() }
                do { try FileManager.default.trashItem(at: app, resultingItemURL: nil) }
                catch {
                    if wasRegistered { try? service.register() }
                    throw error
                }
                NSApp.terminate(nil)
            } catch {
                let failure = NSAlert()
                failure.messageText = localized("انتقال برنامه انجام نشد.", "Could not move the app to Trash.")
                failure.addButton(withTitle: localized("بستن", "Close"))
                failure.runModal()
                monitor.boot()
            }
        }
    }

    private func togglePanel() {
        if panelOpen { closePanel() } else { showPanel() }
    }

    private func closePanel() {
        guard let popup, panelOpen else { return }
        panelOpen = false
        (popup.contentViewController as? GlassPanel)?.dismiss()
        animatePanel(popup, opening: false)
    }

    private func animatePanel(_ popup: AnchoredWindow, opening: Bool) {
        animationGeneration += 1
        let generation = animationGeneration
        let target: CGFloat = opening ? 1 : 0
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            popup.alphaValue = target
            if !opening { popup.orderOut(nil) }
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = opening ? 0.22 : 0.15
            context.timingFunction = CAMediaTimingFunction(name: opening ? .easeOut : .easeIn)
            popup.animator().alphaValue = target
        } completionHandler: { [weak self, weak popup] in
            DispatchQueue.main.async {
                guard self?.animationGeneration == generation, !opening else { return }
                popup?.orderOut(nil)
            }
        }
    }

    private func positionPanel() {
        guard let popup, let button = statusItem?.button, let bar = button.window else { return }
        let anchor = bar.convertToScreen(button.convert(button.bounds, to: nil))
        let visible = (bar.screen ?? NSScreen.main)?.visibleFrame ?? .zero
        let left = max(visible.minX + 6, min(anchor.midX - panelSize.width / 2, visible.maxX - panelSize.width - 6))
        let bottom = min(anchor.minY, visible.isEmpty ? anchor.minY : visible.maxY)
        let available = visible.isEmpty ? panelSize.height : max(60, bottom - visible.minY - 11)
        let height = min(panelSize.height, available)
        let frame = NSRect(x: left, y: bottom - height - 5, width: panelSize.width, height: height)
        if popup.frame != frame { popup.setFrame(frame, display: true) }
    }

    private func showPanel() {
        guard statusItem?.button?.window != nil, !panelOpen else { return }
        if popup == nil {
            let panel = GlassPanel(monitor: monitor, consumption: consumption)
            let window = AnchoredWindow(contentRect: NSRect(origin: .zero, size: panelSize),
                                        styleMask: [.borderless, .nonactivatingPanel],
                                        backing: .buffered, defer: false)
            window.level = .popUpMenu
            window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = false
            window.hidesOnDeactivate = false
            window.contentViewController = panel
            panel.languageChanged = { [weak self] language in self?.setStatusLanguage(language) }
            panel.pickerChanged = { [weak self, weak window] opened in
                guard let self, let window else { return }
                choosingHelper = opened
                window.level = opened ? .normal : .popUpMenu
                if opened { window.orderBack(nil) }
                else if panelOpen { window.makeKeyAndOrderFront(nil) }
            }
            panel.resize = { [weak self] size in
                guard let self, panelSize != size else { return }
                panelSize = size
                positionPanel()
            }
            popup = window
        }
        if !preview { UserDefaults.standard.set(true, forKey: "seen-window") }
        positionPanel()
        guard let popup else { return }
        panelOpen = true
        if !popup.isVisible { popup.alphaValue = 0 }
        popup.makeKeyAndOrderFront(nil)
        (popup.contentViewController as? GlassPanel)?.reveal()
        animatePanel(popup, opening: true)
        let verifyReports = CommandLine.arguments.contains("--verify-reports")
        if preview, verifyReports || CommandLine.arguments.contains("--verify-panel"),
           let panel = popup.contentViewController as? GlassPanel {
            Task {
                do {
                    guard makeStatusMenu().items.filter({ !$0.isSeparatorItem }).map(\.title) ==
                            ["باز کردن", "درباره", "خروج", "حذف برنامه"] else { exit(1) }
                    try await panel.verify()
                    if verifyReports {
                        let first = consumption.reportPage(credit: true, from: "", through: "", page: 0)
                        let next = consumption.reportPage(credit: true, from: "", through: "", page: 1)
                        let filtered = consumption.reportPage(credit: false, from: "", through: "2026-01-01", page: 0)
                        guard first.creditChanges.count == 8, next.creditChanges.count == 1, filtered.count == 0 else { exit(1) }
                        guard let dayStart = ConsumptionService.portalDate("2026-12-16 00:00:00"),
                              let dayEnd = ConsumptionService.portalDate("2026-12-17 00:00:00") else { exit(1) }
                        let hourly = consumption.hourlyUsage(from: dayStart, through: dayEnd)
                        let spread = hourly.reduce(0) { $0 + $1.bytesIn + $1.bytesOut }
                        let busiest = hourly.max { ($0.bytesIn + $0.bytesOut) < ($1.bytesIn + $1.bytesOut) }
                        guard hourly.count == 24, spread >= 785_623_581, spread <= 828_623_583,
                              busiest?.label == "10:00" else {
                            fputs("Hourly spread: \(hourly.count) buckets, \(spread) bytes, peak \(busiest?.label ?? "none")\n", stderr)
                            exit(1)
                        }
                        print("Usage panel and saved-report checks passed.")
                        exit(0)
                    }
                    guard makeStatusMenu().items.filter({ !$0.isSeparatorItem }).map(\.title) ==
                            ["Open", "About", "Quit", "Uninstall"] else { exit(1) }
                    try await panel.verifyHelperPicker()
                    try await Task.sleep(for: .milliseconds(250))
                    guard popup.isVisible else {
                        fputs("Popover closed before toggle.\n", stderr)
                        exit(1)
                    }
                    togglePanel()
                    try await Task.sleep(for: .milliseconds(450))
                    guard !popup.isVisible else {
                        fputs("Popover did not close.\n", stderr)
                        exit(1)
                    }
                    print("Panel checks passed: languages, theme, VPN icon and picker focus, password, traffic, and popover.")
                    exit(0)
                } catch {
                    fputs("Panel verification failed: \(error)\n", stderr)
                    exit(1)
                }
            }
        }
    }
}
