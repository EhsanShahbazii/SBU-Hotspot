import AppKit
import QuartzCore
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let preview = CommandLine.arguments.contains("--preview")
    lazy var monitor = Monitor(preview: preview)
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
