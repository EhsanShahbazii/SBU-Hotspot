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
