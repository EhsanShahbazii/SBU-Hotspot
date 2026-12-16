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
    private var pendingAccount: (String, String)?
    private var writingAccount: (String, String)?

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
            events = ["Portal login confirmed.", "VPN reconnected."]
        }
    }

    func boot() {
        guard !preview else { return }
        guard trafficTimer == nil else { return }
        refreshNetworkReadings()
        trafficTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.sampleTraffic()
                self?.refreshNetworkReadings()
            }
        }
        refreshLoginStatus()
        perform(["__credentials-status"]) { [weak self] status in
            guard let self else { return }
            hasCredentials = status == 0
            start()
        }
    }

    func refreshLoginStatus() {
        if !preview { loginStatus = SMAppService.mainApp.status }
    }

    func changeLogin(enabled: Bool) {
        guard !preview else { return }
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            NSSound.beep()
        }
        refreshLoginStatus()
    }

    func showLoginSettings() {
        if !preview { SMAppService.openSystemSettingsLoginItems() }
    }

    func saveAccount(username: String, password: String) {
        let username = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !username.isEmpty, !password.isEmpty,
              username.rangeOfCharacter(from: .newlines) == nil,
              password.rangeOfCharacter(from: .newlines) == nil else {
            NSSound.beep()
            return
        }
        if preview { previewAccount = (username, password); hasCredentials = true; return }
        if saving { pendingAccount = (username, password); return }
        writingAccount = (username, password)
        saving = true
        perform(["setup"], input: "\(username)\n\(password)\n") { [weak self] status in
            guard let self else { return }
            writingAccount = nil
            saving = false
            if status == 0 { hasCredentials = true }
            else { NSSound.beep() }
            if let pending = pendingAccount {
                pendingAccount = nil
                saveAccount(username: pending.0, password: pending.1)
            } else if status == 0 { start() }
        }
    }

    func loadAccount(_ completion: @escaping (String, String) -> Void) {
        if let account = pendingAccount ?? writingAccount { completion(account.0, account.1); return }
        readSavedAccount { account in
            if let account { completion(account.0, account.1) }
        }
    }

    func readSavedAccount(_ completion: @escaping ((String, String)?) -> Void) {
        guard hasCredentials else { completion(nil); return }
        if preview { completion((previewAccount.username, previewAccount.password)); return }
        let output = Pipe()
        perform(["__read-account"], output: output) { status in
            guard status == 0 else { completion(nil); return }
            let data = output.fileHandleForReading.readDataToEndOfFile()
            guard let account = String(data: data, encoding: .utf8) else { completion(nil); return }
            let fields = account.split(separator: "\n", maxSplits: 1)
            guard fields.count == 2 else { completion(nil); return }
            completion((String(fields[0]), String(fields[1])))
        }
    }

    func savePreferences(_ changed: Preferences) {
        guard preferences != changed else { return }
        let monitoringChanged = preferences.monitoring != changed.monitoring
        preferences = changed
        if preview { return }
        if let encoded = try? JSONEncoder().encode(changed) { defaults.set(encoded, forKey: settingsKey) }
        retry?.cancel()
        pendingPreferences?.cancel()
        if monitoringChanged {
            applyPreferences()
        } else {
            let work = DispatchWorkItem { [weak self] in self?.applyPreferences() }
            pendingPreferences = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
        }
    }

    private func applyPreferences() {
        if let worker {
            restart = preferences.monitoring
            kill(worker.processIdentifier, SIGUSR1)
        } else {
            start()
        }
    }

    func toggleMonitoring() {
        var changed = preferences
        changed.monitoring.toggle()
        savePreferences(changed)
    }

    func shutdown(_ finished: @escaping () -> Void) {
        trafficTimer?.invalidate()
        trafficTimer = nil
        addressTask?.cancel()
        addressTask = nil
        lastAddressCheck = nil
        retry?.cancel()
        pendingPreferences?.cancel()
        guard let worker, worker.isRunning else { finished(); return }
        restart = false
        onStopped = finished
        kill(worker.processIdentifier, SIGUSR1)
    }

    private func command(_ arguments: [String]) -> Process? {
        guard let script = Bundle.main.url(forResource: "sbu-hotspot", withExtension: "sh") else { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [script.path] + arguments
        process.environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "HOME": NSHomeDirectory(),
                               "LANG": "en_US.UTF-8", "SBU_APP_WORKER": "1"]
        return process
    }

    private func perform(_ arguments: [String], input: String? = nil, output: Pipe? = nil, completion: @escaping (Int32) -> Void) {
        guard let process = command(arguments) else { completion(1); return }
        let pipe = Pipe()
        process.standardInput = input == nil ? FileHandle.nullDevice : pipe
        process.standardOutput = output.map { $0 as Any } ?? FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { ended in
            let status = ended.terminationStatus
            DispatchQueue.main.async { completion(status) }
        }
        do {
            try process.run()
            if let input {
                try? pipe.fileHandleForWriting.write(contentsOf: Data(input.utf8))
                try? pipe.fileHandleForWriting.close()
            }
        } catch { completion(1) }
    }

    private func start() {
        guard !preview, worker == nil else { return }
        guard preferences.monitoring else {
            update(.idle, "پایش متوقف است", "هر زمان خواستی می‌توانی اتصال خودکار را دوباره روشن کنی.")
            return
        }
        guard hasCredentials else {
            update(.idle, "آمادهٔ شروع", "برای اتصال خودکار، شناسهٔ بهشتی و رمزت را ذخیره کن.")
            return
        }
        guard let process = command(preferences.arguments) else {
            update(.error, "پایش اجرا نشد", "فایل اجرای پایش در برنامه پیدا نشد.")
            return
        }
        let pipe = Pipe()
        buffer = Data()
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = pipe
        process.standardError = pipe
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty { handle.readabilityHandler = nil; return }
            DispatchQueue.main.async { [weak self] in self?.receive(data) }
        }
        process.terminationHandler = { [weak self] ended in
            let status = ended.terminationStatus
            DispatchQueue.main.async { [weak self] in self?.ended(status) }
        }
        do {
            try process.run()
            worker = process
            update(.working, "در حال بررسی اتصال", "در حال بررسی پورتال دانشگاه و دسترسی به اینترنت.")
        } catch {
            pipe.fileHandleForReading.readabilityHandler = nil
            update(.error, "پایش اجرا نشد", "برنامه را ببند و دوباره باز کن.")
        }
    }

    private func ended(_ status: Int32) {
        worker = nil
        if let onStopped { self.onStopped = nil; onStopped(); return }
        if status == 78 {
            hasCredentials = false
            update(.error, "رمز در دسترس نیست", "اطلاعات ورود را در بخش حساب دانشگاه دوباره ذخیره کن.")
            return
        }
        if restart || !preferences.monitoring {
            restart = false
            start()
            return
        }
        update(.waiting, "پایش متوقف شد", "برنامه تا چند ثانیهٔ دیگر دوباره تلاش می‌کند.")
        let work = DispatchWorkItem { [weak self] in self?.start() }
        retry = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 10, execute: work)
    }

    private func receive(_ data: Data) {
        buffer.append(data)
        while let newline = buffer.firstIndex(of: 10) {
            let line = String(decoding: buffer[..<newline], as: UTF8.self)
            buffer.removeSubrange(...newline)
            guard !line.isEmpty else { continue }
            if line.hasPrefix("SBU_STATS\t") {
                let fields = line.split(separator: "\t")
                if (3...4).contains(fields.count),
                   let stats = PortalStats(volume: String(fields[1]), duration: String(fields[2]),
                                           address: fields.count == 4 ? String(fields[3]) : nil) {
                    portalStats = stats
                }
                continue
            }
            events.insert(line, at: 0)
            if events.count > 12 { events.removeLast() }
            if line.contains("Internet connection is active") {
                update(.online, "اینترنت برقرار است", "پایش روشن است و اتصال به‌طور خودکار بررسی می‌شود.")
            } else if line.contains("Portal unreachable") {
                update(.waiting, "منتظر شبکهٔ دانشگاه", "وقتی پورتال در دسترس باشد، پایش ادامه پیدا می‌کند.")
            } else if line.contains("VPN reconnected") {
                update(.working, "فیلترشکن دوباره وصل شد", "برنامه در حال بررسی دسترسی به اینترنت است.")
            } else if line.contains("Portal login confirmed") {
                update(.working, "ورود به پورتال تأیید شد", "برنامه در حال بررسی دسترسی به اینترنت است.")
            } else if line.contains("Logging out, waiting") || line.contains("Connection lost; checking") {
                if line.contains("Logging out, waiting") || line.contains("Connection lost.") { resetTraffic() }
                update(.working, "در حال بازیابی اتصال", line)
            } else if line.contains("Login not confirmed") || line.contains("cannot control") || line.contains("Could not confirm") || line.contains("VPN status unknown") {
                update(.waiting, "اتصال هنوز برقرار نیست", line)
            }
        }
    }

    private func update(_ health: Health, _ headline: String, _ detail: String) {
        self.health = health
        self.headline = headline
        self.detail = detail
        if health == .online && traffic == nil && !preview { sampleTraffic() }
        if health == .idle || health == .waiting || health == .error { resetTraffic() }
        statusChanged?(health)
    }

    private func resetTraffic() {
        sample = nil
        if traffic != nil { traffic = nil }
        if portalStats != nil { portalStats = nil }
    }

    private func refreshNetworkReadings() {
        guard preferences.monitoring, addressTask == nil,
              let endpoint = URL(string: "https://api64.ipify.org") else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if let lastAddressCheck, now - lastAddressCheck < 8 { return }
        lastAddressCheck = now
        addressTask = Task { [weak self] in
            async let ping = Self.measurePing()
            let detected = await Self.detectPublicAddress(endpoint)
            let latency = await ping
            guard !Task.isCancelled, let self else { return }
            self.addressTask = nil
            if let detected, detected != self.publicAddress { self.publicAddress = detected }
            if latency != self.pingMilliseconds { self.pingMilliseconds = latency }
        }
    }

    private static func measurePing() async -> Int? {
        if let icmp = await measureICMPPing(), icmp >= 1 {
            return icmp
        }
        return await measureHTTPPing()
    }

    private static func measureICMPPing() async -> Int? {
        await withCheckedContinuation { continuation in
            let process = Process()
            let output = Pipe()
            process.executableURL = URL(fileURLWithPath: "/sbin/ping")
            process.arguments = ["-n", "-c", "1", "-W", "1800", "-t", "3", "1.1.1.1"]
            process.environment = ["LC_ALL": "C"]
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            process.terminationHandler = { result in
                guard result.terminationStatus == 0,
                      let response = String(data: output.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8),
                      let reading = response.firstMatch(of: #/time[=<](\d+(?:\.\d+)?)/#),
                      let milliseconds = Double(reading.output.1) else {
                    continuation.resume(returning: nil)
                    return
                }
                // Local TUN interfaces (e.g. Happ/Clash Fake-IP) reply to ICMP locally in < 1 ms.
                guard milliseconds >= 1.0 else {
                    continuation.resume(returning: nil)
                    return
                }
                continuation.resume(returning: Int(exactly: milliseconds.rounded()))
            }
            do { try process.run() }
            catch { continuation.resume(returning: nil) }
        }
    }

    private static func measureHTTPPing() async -> Int? {
        guard let endpoint = URL(string: "https://cp.cloudflare.com/generate_204") else { return nil }
        final class MetricsDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
            var rttMilliseconds: Int?
            func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
                guard let tx = metrics.transactionMetrics.last,
                      let start = tx.requestStartDate,
                      let end = tx.responseStartDate else { return }
                let ms = end.timeIntervalSince(start) * 1000
                if ms > 0 {
                    rttMilliseconds = max(1, Int(ms.rounded()))
                }
            }
        }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 3
        configuration.timeoutIntervalForResource = 4
        let delegate = MetricsDelegate()
        let session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "HEAD"
        guard let (_, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 204 else { return nil }
        return delegate.rttMilliseconds
    }

    private static func detectPublicAddress(_ endpoint: URL) async -> String? {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 5
        configuration.timeoutIntervalForResource = 6
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, response) = try? await session.data(from: endpoint),
              (response as? HTTPURLResponse)?.statusCode == 200,
              data.count <= 64, let text = String(data: data, encoding: .utf8) else { return nil }
        return validIPAddress(text.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    private func sampleTraffic() {
        guard health == .online, preferences.monitoring else { return }
        var current = Traffic()
        guard let interface = CWWiFiClient.shared().interface()?.interfaceName,
              let next = readCounters(interface) else {
            sample = nil
            traffic = current
            return
        }
        if let previous = sample, previous.interface == next.interface, next.time > previous.time,
           next.down >= previous.down, next.up >= previous.up {
            let received = next.down - previous.down
            let sent = next.up - previous.up
            current.downRate = Double(received) / (next.time - previous.time)
            current.upRate = Double(sent) / (next.time - previous.time)
        }
        sample = next
        traffic = current
    }

    func wifiIPv4Addresses() -> Set<String> {
        if preview { return ["192.0.2.11"] }
        guard let interface = CWWiFiClient.shared().interface()?.interfaceName else { return [] }
        var interfaces: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&interfaces) == 0, let first = interfaces else { return [] }
        defer { freeifaddrs(first) }
        var addresses = Set<String>()
        var entry: UnsafeMutablePointer<ifaddrs>? = first
        while let current = entry {
            let info = current.pointee
            entry = info.ifa_next
            guard String(cString: info.ifa_name) == interface,
                  info.ifa_flags & UInt32(IFF_UP) != 0,
                  let address = info.ifa_addr, Int32(address.pointee.sa_family) == AF_INET else { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(address, socklen_t(address.pointee.sa_len), &host, socklen_t(host.count),
                              nil, 0, NI_NUMERICHOST) == 0 else { continue }
            addresses.insert(String(decoding: host.prefix(while: { $0 != 0 }).map(UInt8.init(bitPattern:)), as: UTF8.self))
        }
        return addresses
    }

    private func readCounters(_ interface: String) -> Sample? {
        let index = if_nametoindex(interface)
        guard index > 0 else { return nil }
        var mib: [Int32] = [CTL_NET, PF_LINK, NETLINK_GENERIC, IFMIB_IFDATA, Int32(index), IFDATA_GENERAL]
        var data = ifmibdata()
        var length = MemoryLayout.size(ofValue: data)
        guard sysctl(&mib, u_int(mib.count), &data, &length, nil, 0) == 0 else { return nil }
        return Sample(interface: interface, time: ProcessInfo.processInfo.systemUptime,
                      down: data.ifmd_data.ifi_ibytes, up: data.ifmd_data.ifi_obytes)
    }
}
