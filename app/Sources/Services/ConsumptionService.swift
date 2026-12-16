import Combine
import CryptoKit
import Foundation

@MainActor
final class ConsumptionService: ObservableObject {
    struct OnlineSession: Codable, Identifiable, Equatable {
        let id: String
        let rasIp: String
        let rasDescription: String
        let uniqueId: String
        let loginTime: String
        let ip: String
        let mac: String
        let port: String
        let bytesIn: Double
        let bytesOut: Double
        let inRate: Double
        let outRate: Double
        let durationSeconds: Double
    }

    struct ConnectionRecord: Codable, Identifiable, Equatable {
        let connectionLogId: Int
        let loginTimeFormatted: String
        let logoutTimeFormatted: String
        let durationSeconds: Double
        let bytesIn: Double
        let bytesOut: Double
        let creditUsed: Double
        let successful: Bool
        let remoteIp: String
        let serviceType: String

        var id: Int { connectionLogId }
    }

    struct CreditChangeRecord: Codable, Identifiable, Equatable {
        let creditChangeId: Int
        let changeTimeFormatted: String
        let actionText: String
        let perUserCredit: Double

        var id: Int { creditChangeId }
    }

    struct HourBucket: Encodable, Identifiable, Equatable {
        let start: Double
        let label: String
        let bytesIn: Double
        let bytesOut: Double
        let creditUsed: Double

        var id: Double { start }
    }

    struct Snapshot: Encodable {
        let credit: Double?
        let rechargeDeposit: Double?
        let onlineStatus: Bool?
        let sessions: [OnlineSession]
        let currentDeviceSessionId: String?
        let disconnectingSessionId: String?
        let connections: [ConnectionRecord]
        let creditChanges: [CreditChangeRecord]
        let hourly: [HourBucket]
        let loading: Bool
        let error: String?
        let lastUpdated: Double?
        let reportRevision: Int
    }

    struct ReportPage: Encodable {
        let connections: [ConnectionRecord]
        let creditChanges: [CreditChangeRecord]
        let count: Int
        let page: Int
        let pageCount: Int
    }

    private struct Archive: Codable {
        let connections: [ConnectionRecord]
        let creditChanges: [CreditChangeRecord]
        let lastUpdated: Double
    }

    private struct RpcError: Error {
        let message: String

        var isAuth: Bool {
            let value = message.lowercased()
            return value.contains("session") || value.contains("auth") || value.contains("login") || value.contains("expired")
        }
    }

    @Published private(set) var credit: Double?
    @Published private(set) var rechargeDeposit: Double?
    @Published private(set) var onlineStatus: Bool?
    @Published private(set) var sessions: [OnlineSession] = []
    @Published private(set) var connections: [ConnectionRecord] = []
    @Published private(set) var creditChanges: [CreditChangeRecord] = []
    @Published private(set) var loading = false
    @Published private(set) var errorMessage: String?
    @Published private(set) var lastUpdated: Double?
    @Published private(set) var reportRevision = 0

    private let monitor: Monitor
    private let preview: Bool
    private let rpcURL = URL(string: "http://ibsng.sbu.ac.ir:1237/")!
    private let storeDirectory: URL
    private var sessionId: String?
    private var username: String?
    private var password: String?
    private var refreshTask: Task<Void, Never>?
    @Published private(set) var disconnectingSessionId: String?
    private var cancellables = Set<AnyCancellable>()

    init(monitor: Monitor) {
        self.monitor = monitor
        self.preview = monitor.preview
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("SBU Hotspot", isDirectory: true)
        storeDirectory = support
        if preview { seedPreview() }
        monitor.$hasCredentials
            .removeDuplicates()
            .sink { [weak self] has in
                if has { self?.refresh() }
            }
            .store(in: &cancellables)
    }

    func snapshot() -> Snapshot {
        let localAddresses = sessions.isEmpty ? [] : monitor.wifiIPv4Addresses()
        let matches = sessions.filter { localAddresses.contains($0.ip) }
        return Snapshot(
            credit: credit,
            rechargeDeposit: rechargeDeposit,
            onlineStatus: onlineStatus,
            sessions: sessions,
            currentDeviceSessionId: matches.count == 1 ? matches.first?.id : nil,
            disconnectingSessionId: disconnectingSessionId,
            connections: Array(connections.prefix(60)),
            creditChanges: Array(creditChanges.prefix(60)),
            hourly: recentHourlyUsage(hours: 24),
            loading: loading,
            error: errorMessage,
            lastUpdated: lastUpdated,
            reportRevision: reportRevision
        )
    }

    private static func hourStart(_ timestamp: Double) -> Double {
        let offset = 3.0 * 3600 + 30 * 60
        return ((timestamp + offset) / 3600).rounded(.down) * 3600 - offset
    }

    func recentHourlyUsage(hours: Int) -> [HourBucket] {
        let end = Date()
        let start = Date(timeIntervalSince1970: Self.hourStart(end.timeIntervalSince1970)
            - Double(max(1, hours) - 1) * 3600)
        return hourlyUsage(from: start, through: end)
    }

    func hourlyUsage(from startDate: Date, through endDate: Date) -> [HourBucket] {
        let from = startDate.timeIntervalSince1970
        let to = endDate.timeIntervalSince1970
        guard to > from else { return [] }
        var totals: [Double: [Double]] = [:]
        var hour = Self.hourStart(from)
        while hour < to {
            totals[hour] = [0, 0, 0]
            hour += 3600
        }
        func commit(_ bucket: Double, _ bytesIn: Double, _ bytesOut: Double, _ credit: Double) {
            guard var value = totals[bucket] else { return }
            value[0] += bytesIn
            value[1] += bytesOut
            value[2] += credit
            totals[bucket] = value
        }
        func distribute(login: Double, logout: Double, bytesIn: Double, bytesOut: Double, credit: Double) {
            let span = logout - login
            guard span > 0 else {
                guard login >= from, login < to else { return }
                commit(Self.hourStart(login), bytesIn, bytesOut, credit)
                return
            }
            let visibleStart = max(login, from)
            let visibleEnd = min(logout, to)
            guard visibleEnd > visibleStart else { return }
            var cursor = visibleStart
            while cursor < visibleEnd {
                let bucket = Self.hourStart(cursor)
                let step = min(visibleEnd, bucket + 3600) - cursor
                let share = step / span
                commit(bucket, bytesIn * share, bytesOut * share, credit * share)
                cursor += step
            }
        }
        let parser = portalDateFormatter()
        for record in connections where record.successful {
            guard let login = parser.date(from: record.loginTimeFormatted),
                  let logout = parser.date(from: record.logoutTimeFormatted) else { continue }
            distribute(login: login.timeIntervalSince1970, logout: logout.timeIntervalSince1970,
                       bytesIn: record.bytesIn, bytesOut: record.bytesOut, credit: record.creditUsed)
        }
        let now = Date().timeIntervalSince1970
        for session in sessions {
            guard let login = parser.date(from: session.loginTime) else { continue }
            let logged = connections.contains { record in
                record.loginTimeFormatted == session.loginTime && record.bytesIn == session.bytesIn
                    && record.bytesOut == session.bytesOut
            }
            guard !logged else { continue }
            distribute(login: login.timeIntervalSince1970, logout: max(now, login.timeIntervalSince1970),
                       bytesIn: session.bytesIn, bytesOut: session.bytesOut, credit: 0)
        }
        let clock = DateFormatter()
        clock.locale = Locale(identifier: "en_US_POSIX")
        clock.timeZone = TimeZone(identifier: "Asia/Tehran")
        clock.dateFormat = "HH:mm"
        return totals.keys.sorted().map { start in
            let value = totals[start] ?? [0, 0, 0]
            return HourBucket(start: start * 1000, label: clock.string(from: Date(timeIntervalSince1970: start)),
                              bytesIn: value[0], bytesOut: value[1], creditUsed: value[2])
        }
    }

    func refresh() {
        guard !preview, refreshTask == nil, disconnectingSessionId == nil else { return }
        refreshTask = Task { [weak self] in
            guard let self else { return }
            defer { self.refreshTask = nil }
            await self.performRefresh()
        }
    }

    func refreshIfNeeded() {
        if let lastUpdated, Date().timeIntervalSince1970 * 1000 - lastUpdated < 60_000 { return }
        refresh()
    }

    func answer(_ query: UsageAssistant.Query, persian: Bool) -> String {
        func label(_ fa: String, _ en: String) -> String { persian ? fa : en }
        let locale = Locale(identifier: persian ? "fa_IR" : "en_US")
        func number(_ value: Double) -> String {
            value.formatted(.number.precision(.fractionLength(0...2)).locale(locale))
        }
        func volume(_ bytes: Double) -> String {
            if bytes >= 1_000_000_000 { return number(bytes / 1_000_000_000) + label(" گیگابایت", " GB") }
            return number(bytes / 1_000_000) + label(" مگابایت", " MB")
        }
        func creditAmount(_ value: Double) -> String { number(value) + label(" مگابایت", " MB") }
        func clockLabel(_ value: String) -> String {
            guard persian else { return value }
            let digits: [Character: Character] = ["0": "۰", "1": "۱", "2": "۲", "3": "۳", "4": "۴",
                                                  "5": "۵", "6": "۶", "7": "۷", "8": "۸", "9": "۹"]
            return String(value.map { digits[$0] ?? $0 })
        }
        let missing = label("هنوز داده‌ای همگام نشده. وضعیت همگام‌سازی را در تب مصرف ببین.",
                            "No data has synced yet. Check the sync status in the Usage tab.")
        switch query.metric {
        case .unsupported:
            return label("می‌تونم دربارهٔ مصرف، اعتبار و اتصال‌های اینترنت بهشتی جواب بدم. سؤال یا بازه رو دقیق‌تر بگو.",
                         "I can answer about campus internet usage, credit, and sessions. Try a more specific question or date range.")
        case .help:
            return label("مثلاً بپرس: هفتهٔ پیش چقدر دانلود کردم؟ یا از ۱ تا ۱۰ آذر چند اتصال داشتم؟",
                         "Try asking how much you downloaded last week or how many sessions you had between two dates.")
        case .currentCredit:
            guard credit != nil || rechargeDeposit != nil else { return missing }
            return label("**اعتبار فعلی:** ", "**Current credit:** ") + (credit.map(creditAmount) ?? "—")
                + "\n\n" + label("**اعتبار ذخیره:** ", "**Reserve credit:** ") + (rechargeDeposit.map(creditAmount) ?? "—")
        case .online:
            guard onlineStatus != nil else { return missing }
            return label("تعداد اتصال‌های آنلاین در آخرین بررسی: ", "Online sessions at last check: ") + number(Double(sessions.count))
        default: break
        }
        guard let lastUpdated else { return missing }
        if let hours = query.lastHours {
            let end = Date()
            let start = end.addingTimeInterval(-Double(hours) * 3600)
            let buckets = hourlyUsage(from: start, through: end)
            let parser = portalDateFormatter()
            let window = DateIntervalFormatter()
            window.locale = locale
            window.calendar = Calendar(identifier: persian ? .persian : .gregorian)
            window.timeZone = parser.timeZone
            window.dateStyle = .medium
            window.timeStyle = .short
            let range = label("**بازهٔ ", "**Last ") + number(Double(hours)) + label(" ساعت**", " hours**")
                + "\n\n" + window.string(from: start, to: end)
            let caveat = label(
                "مصرف هر نشست به نسبت زمانش بین ساعت‌های ورود و خروج پخش شده است، پس این عدد تخمینی از گزارش‌های اتصال و نشست‌های جاری است.",
                "Each session's usage is spread proportionally across its login and logout times, so this is an estimate from the connection log and live sessions.")
            let synced = Date(timeIntervalSince1970: lastUpdated / 1000).formatted(
                .dateTime.month().day().hour().minute().locale(locale))
            let syncNote = label("آخرین همگام‌سازی: ", "Last sync: ") + synced
            let down = buckets.reduce(0) { $0 + $1.bytesIn }
            let up = buckets.reduce(0) { $0 + $1.bytesOut }
            guard down + up > 0 else {
                return [range, label("در این بازه مصرفی ثبت نشده است.",
                                     "No usage was recorded within this window."),
                        caveat, syncNote].joined(separator: "\n\n")
            }
            let total = query.metric == .download ? down : query.metric == .upload ? up : down + up
            let title: String
            switch query.metric {
            case .download: title = label("دانلود ثبت‌شده", "Recorded download")
            case .upload: title = label("آپلود ثبت‌شده", "Recorded upload")
            default: title = label("مصرف ثبت‌شده", "Recorded usage")
            }
            let result = "**" + title + ": " + volume(total) + "**"
            let average = query.averagePerHour == true
                ? label("میانگین ثبت‌شده: ", "Recorded average: ") + volume(total / Double(hours)) + label(" در ساعت", " per hour")
                : ""
            let busiest = buckets.max { ($0.bytesIn + $0.bytesOut) < ($1.bytesIn + $1.bytesOut) }
            let volumeOf: (HourBucket) -> Double = query.metric == .download
                ? { $0.bytesIn } : query.metric == .upload ? { $0.bytesOut } : { $0.bytesIn + $0.bytesOut }
            let peak = busiest.map { bucket in
                label("بیشترین مصرف: ", "Busiest hour: ") + clockLabel(bucket.label) + " · " + volume(volumeOf(bucket))
            } ?? ""
            return [range, result, average, peak, caveat, syncNote].filter { !$0.isEmpty }.joined(separator: "\n\n")
        }
        func matches(_ stamp: String) -> Bool {
            let day = String(stamp.prefix(10))
            return day.count == 10 && (query.from.map { day >= $0 } ?? true)
                && (query.through.map { day <= $0 } ?? true)
        }
        func displayDay(_ value: String?) -> String {
            guard let value,
                  let date = portalDateFormatter().date(from: value + " 12:00:00") else { return "—" }
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.calendar = Calendar(identifier: persian ? .persian : .gregorian)
            formatter.timeZone = TimeZone(identifier: "Asia/Tehran")
            formatter.dateStyle = .medium
            return formatter.string(from: date)
        }
        let range: String
        switch (query.from, query.through) {
        case let (from?, through?) where from == through: range = displayDay(from)
        case let (from?, through?): range = displayDay(from) + label(" تا ", " to ") + displayDay(through)
        case (let from?, nil): range = label("از ", "From ") + displayDay(from)
        case (nil, let through?): range = label("تا ", "Through ") + displayDay(through)
        case (nil, nil): range = label("همهٔ گزارش‌های ذخیره‌شده", "All saved reports")
        }
        let result: String
        if query.metric == .creditChanges {
            let changes = creditChanges.filter { matches($0.changeTimeFormatted) }
            let added = changes.reduce(0) { $0 + max(0, $1.perUserCredit) }
            let deducted = changes.reduce(0) { $0 + max(0, -$1.perUserCredit) }
            result = label("تغییر اعتبار: ", "Credit changes: ") + number(Double(changes.count))
                + "\n" + label("افزایش: ", "Added: ") + creditAmount(added)
                + "\n" + label("کاهش: ", "Deducted: ") + creditAmount(deducted)
        } else {
            let records = connections.filter { matches($0.loginTimeFormatted) }
            let successful = records.filter(\.successful)
            let down = successful.reduce(0) { $0 + $1.bytesIn }
            let up = successful.reduce(0) { $0 + $1.bytesOut }
            switch query.metric {
            case .download: result = label("دانلود: ", "Download: ") + volume(down)
            case .upload: result = label("آپلود: ", "Upload: ") + volume(up)
            case .connections:
                result = label("اتصال موفق: ", "Successful sessions: ") + number(Double(successful.count))
                    + "\n" + label("ناموفق: ", "Failed: ") + number(Double(records.count - successful.count))
            case .duration:
                let minutes = successful.reduce(0) { $0 + $1.durationSeconds } / 60
                result = label("زمان اتصال: ", "Connected for: ") + number(minutes) + label(" دقیقه", " min")
            case .creditUsed:
                result = label("اعتبار مصرف‌شده: ", "Credit used: ") + creditAmount(successful.reduce(0) { $0 + $1.creditUsed })
            default:
                result = label("مصرف کل: ", "Total usage: ") + volume(down + up)
                    + "\n" + label("دانلود: ", "Download: ") + volume(down)
                    + " · " + label("آپلود: ", "Upload: ") + volume(up)
            }
        }
        let synced = Date(timeIntervalSince1970: lastUpdated / 1000).formatted(
            .dateTime.month().day().hour().minute().locale(locale))
        let source = query.metric == .creditChanges
            ? label("بر اساس تغییرات ذخیره‌شده.", "Based on saved credit changes.")
            : label("بر اساس زمان شروع اتصال‌های ثبت‌شده؛ نشست‌های جاری در جمع نیستند.",
                    "Grouped by session start; active sessions are excluded.")
        let lines = result.components(separatedBy: "\n")
        let summary = "**" + lines[0] + "**"
        let breakdown = lines.dropFirst().map { "- " + $0 }.joined(separator: "\n")
        return ([range, summary, breakdown, source, label("آخرین همگام‌سازی: ", "Last sync: ") + synced])
            .filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    func reportPage(credit: Bool, from: String, through: String, page: Int) -> ReportPage {
        func matches(_ timestamp: String) -> Bool {
            let date = String(timestamp.prefix(10))
            return (from.isEmpty || date >= from) && (through.isEmpty || date <= through)
        }
        let matchingConnections = credit ? [] : connections.filter { matches($0.loginTimeFormatted) }
        let matchingCredits = credit ? creditChanges.filter { matches($0.changeTimeFormatted) } : []
        let count = matchingConnections.count + matchingCredits.count
        let size = 8
        let pageCount = max(1, (count + size - 1) / size)
        let current = min(max(0, page), pageCount - 1)
        return ReportPage(
            connections: Array(matchingConnections.dropFirst(current * size).prefix(size)),
            creditChanges: Array(matchingCredits.dropFirst(current * size).prefix(size)),
            count: count, page: current, pageCount: pageCount
        )
    }

    func disconnect(sessionId: String) {
        guard disconnectingSessionId == nil, let session = sessions.first(where: { $0.id == sessionId }),
              !session.uniqueId.isEmpty, !session.uniqueId.contains(","), validIPAddress(session.rasIp) != nil else { return }
        if preview {
            sessions.removeAll { $0.id == sessionId }
            onlineStatus = !sessions.isEmpty
            return
        }
        let account = username
        disconnectingSessionId = sessionId
        errorMessage = nil
        Task { [weak self] in
            guard let self else { return }
            var finished = false
            defer {
                disconnectingSessionId = nil
                if finished { refresh() }
            }
            do {
                await refreshTask?.value
                try await prepareAccount()
                guard username == account, sessions.contains(where: {
                    $0.id == sessionId && $0.loginTime == session.loginTime
                }) else { return }
                _ = try await callUser("user.killMe", params: [
                    "ras_ip": session.rasIp, "unique_id_val": session.uniqueId
                ])
                sessions.removeAll { $0.id == sessionId }
                onlineStatus = !sessions.isEmpty
                finished = true
            } catch let error as RpcError {
                self.errorMessage = Self.friendly(error.message)
            } catch {
                self.errorMessage = "قطع اتصال انجام نشد."
            }
        }
    }

    private func performRefresh() async {
        guard !loading else { return }
        loading = true
        errorMessage = nil
        defer { loading = false }
        do {
            try await prepareAccount()
            let syncStarted = Date().timeIntervalSince1970 * 1000
            let info = try await callUser("user.getUserInfo")
            applyUserInfo(info)
            let fetched = try await fetchConnections(info)
            let changes = try await fetchCreditChanges()
            guard !fetched.isEmpty || !changes.isEmpty || lastUpdated == nil else {
                try save(updated: syncStarted)
                lastUpdated = syncStarted
                return
            }
            mergeConnections(fetched)
            mergeCreditChanges(changes)
            reportRevision += 1
            try save(updated: syncStarted)
            lastUpdated = syncStarted
        } catch let error as RpcError {
            errorMessage = Self.friendly(error.message)
        } catch {
            errorMessage = "ارتباط با سامانه برقرار نشد."
        }
    }

    private func applyUserInfo(_ result: Any) {
        guard let dict = result as? [String: Any] else { return }
        onlineStatus = dict["online_status"] as? Bool
        let basic = dict["basic_info"] as? [String: Any]
        credit = Self.number(basic?["credit"])
        rechargeDeposit = Self.number(basic?["recharge_deposit"])
        let rows = dict["internet_onlines"] as? [[Any]] ?? []
        sessions = rows.enumerated().compactMap { index, row in Self.parseSession(row, index: index) }
    }

    private func portalDateFormatter() -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Asia/Tehran")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }

    static func portalDate(_ stamp: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "Asia/Tehran")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.date(from: stamp)
    }

    private func fetchCreditChanges() async throws -> [CreditChangeRecord] {
        var conditions: [String: Any] = [:]
        if let lastUpdated {
            let since = Date(timeIntervalSince1970: lastUpdated / 1000 - 3600)
            conditions = ["change_time_from": portalDateFormatter().string(from: since),
                          "change_time_from_unit": "gregorian"]
        }
        return try await fetchReport("report.getCreditChanges", sortBy: "change_time",
            conditions: conditions, parse: Self.parseCreditChange)
    }

    private func fetchConnections(_ info: Any) async throws -> [ConnectionRecord] {
        let formatter = portalDateFormatter()
        let now = Date().addingTimeInterval(1)
        guard let user = info as? [String: Any], let basic = user["basic_info"] as? [String: Any],
              let created = formatter.date(from: Self.string(basic["creation_date"])), created < now else {
            throw RpcError(message: "INVALID_REPORT_DATE")
        }
        var records: [ConnectionRecord] = []
        var through = now
        let since = lastUpdated.map { Date(timeIntervalSince1970: $0 / 1000 - 86400) } ?? created
        let earliest = max(created, since)
        while through > earliest {
            let from = max(earliest, through.addingTimeInterval(-30 * 86400))
            let page: [ConnectionRecord] = try await fetchReport("report.getConnections", sortBy: "login_time",
                conditions: ["login_time_from": formatter.string(from: from), "login_time_from_unit": "gregorian",
                             "login_time_to": formatter.string(from: through), "login_time_to_unit": "gregorian"],
                parse: Self.parseConnection)
            records.append(contentsOf: page)
            through = from
        }
        return records
    }

    private func fetchReport<Record: Identifiable>(
        _ method: String, sortBy: String, conditions: [String: Any] = [:], parse: ([String: Any]) -> Record?
    ) async throws -> [Record] {
        var result: [Record] = []
        var seen = Set<Record.ID>()
        var offset = 0
        var expected = 0
        repeat {
            let payload = try await callUser(method, params: [
                "conds": conditions, "from": offset, "to": offset + 500,
                "sort_by": sortBy, "desc": false
            ])
            guard let dict = payload as? [String: Any], let report = dict["report"] as? [[String: Any]],
                  let total = Self.int(dict["total_rows"]), total >= 0 else {
                throw RpcError(message: "INVALID_REPORT")
            }
            if offset == 0 { expected = total }
            if report.isEmpty && offset < expected { throw RpcError(message: "INCOMPLETE_REPORT") }
            for row in report {
                guard let record = parse(row), seen.insert(record.id).inserted else {
                    throw RpcError(message: "INCOMPLETE_REPORT")
                }
                result.append(record)
            }
            offset += report.count
        } while offset < expected
        return result
    }

    private func mergeConnections(_ incoming: [ConnectionRecord]) {
        var map = Dictionary(connections.map { ($0.connectionLogId, $0) }, uniquingKeysWith: { _, new in new })
        for item in incoming { map[item.connectionLogId] = item }
        connections = map.values.sorted { ($0.loginTimeFormatted, $0.id) > ($1.loginTimeFormatted, $1.id) }
    }

    private func mergeCreditChanges(_ incoming: [CreditChangeRecord]) {
        var map = Dictionary(creditChanges.map { ($0.creditChangeId, $0) }, uniquingKeysWith: { _, new in new })
        for item in incoming { map[item.creditChangeId] = item }
        creditChanges = map.values.sorted { ($0.changeTimeFormatted, $0.id) > ($1.changeTimeFormatted, $1.id) }
    }

    private func archiveURL(for username: String) -> URL {
        let key = SHA256.hash(data: Data(username.utf8)).map { String(format: "%02x", $0) }.joined()
        return storeDirectory.appendingPathComponent("reports-\(key).json")
    }

    private func save(updated: Double) throws {
        guard let username else { throw RpcError(message: "no_credentials") }
        try FileManager.default.createDirectory(at: storeDirectory, withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700])
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: storeDirectory.path)
        let archive = Archive(connections: connections, creditChanges: creditChanges, lastUpdated: updated)
        try JSONEncoder().encode(archive).write(to: archiveURL(for: username), options: [.atomic, .completeFileProtection])
    }

    private func prepareAccount() async throws {
        guard let (name, secret) = await loadAccount() else { throw RpcError(message: "no_credentials") }
        if username != name {
            let archive = Self.load(Archive.self, from: archiveURL(for: name))
            connections = archive?.connections ?? []
            creditChanges = archive?.creditChanges ?? []
            lastUpdated = archive?.lastUpdated
            credit = nil
            rechargeDeposit = nil
            sessions = []
            onlineStatus = nil
            reportRevision += 1
        }
        if username != name || password != secret { sessionId = nil }
        username = name
        password = secret
    }

    private func credentials() async throws -> (String, String) {
        if let username, let password { return (username, password) }
        guard monitor.hasCredentials else { throw RpcError(message: "no_credentials") }
        let account = await loadAccount()
        guard let account else { throw RpcError(message: "no_credentials") }
        username = account.0
        password = account.1
        return account
    }

    private func loadAccount() async -> (String, String)? {
        await withCheckedContinuation { continuation in
            monitor.readSavedAccount { account in
                continuation.resume(returning: account)
            }
        }
    }

    private func ensureSession() async throws {
        if sessionId != nil { return }
        let account = try await credentials()
        let payload: [String: Any] = [
            "auth_remoteaddr": "127.0.0.1",
            "auth_type": "ANONYMOUS",
            "auth_name": "ANONYMOUS",
            "auth_pass": "ANONYMOUS",
            "login_auth_name": account.0,
            "login_auth_pass": account.1,
            "login_auth_type": "NORMAL_USER",
            "create_session": true
        ]
        let result = try await rpcRaw(method: "login.login", params: payload)
        guard let session = result as? String, !session.isEmpty else {
            throw RpcError(message: "EMPTY_SESSION")
        }
        sessionId = session
    }

    private func callUser(_ method: String, params: [String: Any] = [:], retry: Bool = true) async throws -> Any {
        try await ensureSession()
        guard let sessionId, let username else { throw RpcError(message: "no_session") }
        var full = params
        full["auth_remoteaddr"] = "127.0.0.1"
        full["auth_type"] = "NORMAL_USER"
        full["auth_name"] = username
        full["auth_session"] = sessionId
        do {
            return try await rpcRaw(method: method, params: full)
        } catch let error as RpcError where retry && error.isAuth {
            self.sessionId = nil
            return try await callUser(method, params: params, retry: false)
        }
    }

    private func rpcRaw(method: String, params: [String: Any]) async throws -> Any {
        var request = URLRequest(url: rpcURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 15
        request.httpBody = try JSONSerialization.data(withJSONObject: ["method": method, "params": params])
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw RpcError(message: "HTTP")
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw RpcError(message: "INVALID_RESPONSE")
        }
        if let error = json["error"] as? String, !error.isEmpty {
            throw RpcError(message: error)
        }
        guard let result = json["result"], !(result is NSNull) || method == "user.killMe" else {
            throw RpcError(message: "EMPTY_RESULT")
        }
        return result
    }

    private func seedPreview() {
        applyUserInfo([
            "basic_info": ["credit": 14.72, "recharge_deposit": 10_772],
            "attrs": ["recharge_credit": 100],
            "online_status": true
        ])
        sessions = [
            OnlineSession(
                id: "194.225.24.19-2161888985", rasIp: "194.225.24.19", rasDescription: "Hotspot-Wireless",
                uniqueId: "2161888985", loginTime: "2026-12-16 10:24:04", ip: "192.0.2.11",
                mac: "CC:2D:E0:1E:6E:58", port: "ether1", bytesIn: 724_000_646, bytesOut: 61_622_936,
                inRate: 114_114, outRate: 3_253, durationSeconds: 3600
            ),
            OnlineSession(
                id: "192.0.2.1-preview-2", rasIp: "192.0.2.1", rasDescription: "Campus Wi-Fi",
                uniqueId: "preview-2", loginTime: "2026-12-16 10:20:00", ip: "192.0.2.20",
                mac: "02:00:00:00:00:20", port: "ether2", bytesIn: 41_000_000, bytesOut: 2_000_000,
                inRate: 9_000, outRate: 1_250, durationSeconds: 3840
            )
        ]
        connections = [
            ConnectionRecord(
                connectionLogId: 1, loginTimeFormatted: "2026-12-16 10:24:04",
                logoutTimeFormatted: "2026-12-16 11:24:04", durationSeconds: 3600,
                bytesIn: 724_000_646, bytesOut: 61_622_936, creditUsed: 0.79, successful: true,
                remoteIp: "172.20.176.122", serviceType: "Hotspot-Wireless"
            )
        ]
        creditChanges = (1...9).reversed().map { index in
            CreditChangeRecord(
                creditChangeId: index, changeTimeFormatted: "2026-12-\(10 + index) 09:00:00",
                actionText: "AUTO_RECHARGE", perUserCredit: 100
            )
        }
        lastUpdated = Date().timeIntervalSince1970 * 1000
    }

    private static func friendly(_ raw: String) -> String {
        let value = raw.lowercased()
        if value.contains("no_credentials") { return "ابتدا حساب دانشگاه را ذخیره کن." }
        if value.contains("wrong_password") || value.contains("authentication") { return "شناسه یا رمز عبور صحیح نیست." }
        if value.contains("network") || value.contains("http") || value.contains("timeout") {
            return "ارتباط با سامانه IBSng برقرار نشد."
        }
        return "درخواست انجام نشد؛ دوباره تلاش کن."
    }

    private static func parseSession(_ row: [Any], index: Int) -> OnlineSession? {
        guard row.count >= 14 else { return nil }
        let rasIp = string(row[0])
        let uniqueId = string(row[2])
        let loginTime = string(row[3])
        let duration = Self.durationSeconds(since: loginTime)
        return OnlineSession(
            id: "\(rasIp)-\(uniqueId.isEmpty ? String(index) : uniqueId)",
            rasIp: rasIp,
            rasDescription: string(row[1]),
            uniqueId: uniqueId,
            loginTime: loginTime,
            ip: string(row[4]),
            mac: string(row[7]),
            port: string(row[8]),
            bytesIn: number(row[9]) ?? 0,
            bytesOut: number(row[10]) ?? 0,
            inRate: number(row[11]) ?? 0,
            outRate: number(row[12]) ?? 0,
            durationSeconds: duration
        )
    }

    private static func parseConnection(_ row: [String: Any]) -> ConnectionRecord? {
        guard let id = int(row["connection_log_id"]) else { return nil }
        return ConnectionRecord(
            connectionLogId: id,
            loginTimeFormatted: string(row["login_time_formatted"]),
            logoutTimeFormatted: string(row["logout_time_formatted"]),
            durationSeconds: number(row["duration_seconds"]) ?? 0,
            bytesIn: number(row["bytes_in"]) ?? 0,
            bytesOut: number(row["bytes_out"]) ?? 0,
            creditUsed: number(row["credit_used"]) ?? 0,
            successful: string(row["successful"]) == "t",
            remoteIp: string(row["remote_ip"]),
            serviceType: string(row["service_type"])
        )
    }

    private static func parseCreditChange(_ row: [String: Any]) -> CreditChangeRecord? {
        guard let id = int(row["credit_change_id"]) else { return nil }
        return CreditChangeRecord(
            creditChangeId: id,
            changeTimeFormatted: string(row["change_time_formatted"]),
            actionText: string(row["action_text"]),
            perUserCredit: number(row["per_user_credit"]) ?? 0
        )
    }

    private static func durationSeconds(since loginTime: String) -> Double {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        formatter.timeZone = TimeZone(secondsFromGMT: 3 * 3600 + 30 * 60)
        guard let date = formatter.date(from: loginTime) else { return 0 }
        return max(0, Date().timeIntervalSince(date))
    }

    private static func string(_ value: Any?) -> String {
        if let text = value as? String { return text }
        if let number = value as? NSNumber { return number.stringValue }
        return ""
    }

    private static func number(_ value: Any?) -> Double? {
        if let number = value as? NSNumber { return number.doubleValue }
        if let text = value as? String { return Double(text.trimmingCharacters(in: .whitespaces)) }
        return nil
    }

    private static func int(_ value: Any?) -> Int? {
        if let number = value as? NSNumber { return number.intValue }
        if let text = value as? String { return Int(text.trimmingCharacters(in: .whitespaces)) }
        return nil
    }

    private static func load<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

}
