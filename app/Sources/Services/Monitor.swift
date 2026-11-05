import AppKit
import Combine
import CoreWLAN
import Darwin
import ServiceManagement

@MainActor
final class Monitor: ObservableObject {
    struct Traffic: Encodable {
        var downRate: Double?
        var upRate: Double?
    }

    struct PortalStats: Encodable {
        let startedAt: Double
        let down: UInt64
        let up: UInt64
        let address: String?

        init?(volume: String, duration: String, address: String?, now: Date = Date()) {
            let pair = volume.split(separator: "/")
            guard pair.count == 2, let up = Self.bytes(pair[0]), let down = Self.bytes(pair[1]),
                  let parsed = duration.wholeMatch(of: #/(?:(\d{1,8})w)?(?:(\d{1,8})d)?(?:(\d{1,8})h)?(?:(\d{1,8})m)?(?:(\d{1,8})s)?/#),
                  !duration.isEmpty else { return nil }
            let components = [parsed.output.1, parsed.output.2, parsed.output.3, parsed.output.4, parsed.output.5]
            let seconds = zip(components, [604800, 86400, 3600, 60, 1]).reduce(0) { total, entry in
                total + (entry.0.flatMap { Int($0) } ?? 0) * entry.1
            }
            guard seconds <= Int(now.timeIntervalSince1970) else { return nil }
            self.startedAt = (now.timeIntervalSince1970 - Double(seconds)) * 1000
            self.up = up
            self.down = down
            self.address = address.flatMap(validIPAddress)
        }

        private static func bytes(_ input: Substring) -> UInt64? {
            let text = input.trimmingCharacters(in: .whitespaces)
            guard let parsed = text.wholeMatch(of: #/(\d+(?:\.\d+)?)\s*([A-Za-z]*)/#),
                  let quantity = Double(parsed.output.1) else { return nil }
            let unit = parsed.output.2.lowercased()
            let multipliers: [String: Double] = [
                "": 1, "b": 1, "kb": 1_000, "mb": 1_000_000, "gb": 1_000_000_000, "tb": 1_000_000_000_000,
                "kib": 1024, "mib": 1_048_576, "gib": 1_073_741_824, "tib": 1_099_511_627_776
            ]
            guard let multiplier = multipliers[unit] else { return nil }
            return UInt64(exactly: (quantity * multiplier).rounded())
        }
    }

    private struct Sample {
        let interface: String
        let time: Double
        let down: UInt64
        let up: UInt64
    }

    @Published private(set) var traffic: Traffic?
    @Published private(set) var portalStats: PortalStats?
    @Published private(set) var publicAddress: String?
    @Published private(set) var pingMilliseconds: Int?
    private var sample: Sample?
    private var trafficTimer: Timer?
    private var lastAddressCheck: TimeInterval?
    private var addressTask: Task<Void, Never>?
    @Published var preferences: Preferences
    @Published var hasCredentials = false
    @Published var loginStatus: SMAppService.Status = .notRegistered
    @Published var headline = "آمادهٔ شروع"
    @Published var detail = "برای اتصال خودکار، شناسهٔ بهشتی و رمزت را ذخیره کن."
    @Published var health: Health = .idle
    @Published var saving = false
    @Published var events: [String] = []
    let preview: Bool
    var statusChanged: ((Health) -> Void)?
    private var worker: Process?
    private var restart = false
    private var buffer = Data()
    private var retry: DispatchWorkItem?
    private var pendingPreferences: DispatchWorkItem?
    private var onStopped: (() -> Void)?
    private let defaults = UserDefaults.standard
    private let settingsKey = "hotspot-settings-v1"
    private var previewAccount = (username: "preview.user", password: "saved-preview-password")

    enum Health: String {
        case idle, working, online, waiting, error
        var symbol: String {
            switch self {
            case .idle: "wifi.slash"
            case .working: "arrow.trianglehead.clockwise"
            case .online: "wifi"
            case .waiting: "wifi.exclamationmark"
            case .error: "exclamationmark.circle"
            }
        }
    }

    init(preview: Bool = false) {
        self.preview = preview
        if !preview, let saved = UserDefaults.standard.data(forKey: "hotspot-settings-v1"),
           let configuration = try? JSONDecoder().decode(Preferences.self, from: saved) {
            preferences = configuration
        } else {
            preferences = Preferences()
        }
        if preview {
            hasCredentials = true
            loginStatus = .enabled
            update(.online, "اینترنت برقرار است", "پایش روشن است و اتصال به‌طور خودکار بررسی می‌شود.")
            traffic = Traffic(downRate: 238_000, upRate: 17_600)
            publicAddress = "198.51.100.20"
            pingMilliseconds = 42
            receive(Data("SBU_STATS\t14.9 MiB / 186.2 MiB\t53m1s\t192.0.2.10\n".utf8))
