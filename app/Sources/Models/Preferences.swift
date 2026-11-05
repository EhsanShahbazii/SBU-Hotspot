import Foundation
import Darwin

enum AppIdentity {
    static let persianName = "اینترنت بهشتی"
    static let englishName = "Beheshti Wi-Fi"
}

func validIPAddress(_ text: String) -> String? {
    guard !text.isEmpty, text.utf8.count <= 45, !text.utf8.contains(0) else { return nil }
    var ipv4 = in_addr()
    var ipv6 = in6_addr()
    return inet_pton(AF_INET, text, &ipv4) == 1 || inet_pton(AF_INET6, text, &ipv6) == 1 ? text : nil
}

func persianDigits(_ value: String) -> String {
    String(value.map { character in
        if let digit = character.wholeNumberValue, digit < 10 {
            return Array("۰۱۲۳۴۵۶۷۸۹")[digit]
        }
        return character
    })
}

struct Preferences: Codable, Equatable {
    var monitoring = true
    var nightly = true
    var hour = 0
    var minute = 0
    var delay = 15
    var interval = 5
    var vpnHelper = ""

    var arguments: [String] {
        var result = ["monitor", "--delay", String(delay), "--interval", String(interval)]
        result += nightly ? ["--reset-at", String(format: "%02d:%02d", hour, minute)] : ["--no-schedule"]
        if !vpnHelper.isEmpty { result += ["--vpn-helper", vpnHelper] }
        return result
    }

    var scheduleLabel: String {
        guard nightly else { return "خاموش" }
        return persianDigits(String(format: "%02d:%02d", hour, minute))
    }
}
