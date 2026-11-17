import AppKit
import ServiceManagement

@main
struct HotspotApp {
    @MainActor static func main() {
        if CommandLine.arguments.contains("--unregister-login") {
            do {
                if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
                exit(0)
            } catch { exit(1) }
        }
        if CommandLine.arguments.contains("--register-login") {
            do {
                let service = SMAppService.mainApp
                if service.status != .enabled && service.status != .requiresApproval { try service.register() }
                print(service.status == .enabled ? "اجرای خودکار فعال است." : "تأیید در تنظیمات ورود مک لازم است.")
                exit(service.status == .enabled ? 0 : 2)
            } catch {
                fputs("ثبت اجرای خودکار ممکن نشد: \(error.localizedDescription)\n", stderr)
                exit(1)
            }
        }
        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }
}
