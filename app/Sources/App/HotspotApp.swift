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
