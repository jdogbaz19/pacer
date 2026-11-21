import AppKit

/// Reads Gemini plan usage from the Gemini Mac app: the limits its Usage panel shows for each model group (e.g.
/// "Gemini Models", "Claude and GPT models"). gemini.google.com/usage only has the separate chat limits.
/// The app runs a local helper (Antigravity's "agy") that serves its own quota call on a random localhost port.
/// Since helper 2.x ("hub" mode) the port and CSRF token are in a discovery file the helper writes for local tools,
/// ~/.gemini/antigravity/daemon/hub_<port>.json. Older helpers put the port in their log and the token in their home
/// page; that's still tried as a fallback. The token is used only for this one local call and never stored or logged.
enum GeminiAppQuota {
    static let bundleID = "com.google.GeminiMacOS"

    /// Gemini accounts read their usage from the app whenever it's on this Mac.
    static var isInstalled: Bool { NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil }

    static func open() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    /// The real home folder (inside the sandbox, NSHomeDirectory() is the app's container).
    private static var antigravityFolder: URL {
        let home = getpwuid(getuid()).flatMap { $0.pointee.pw_dir.map { String(cString: $0) } } ?? NSHomeDirectory()
        return URL(fileURLWithPath: home).appendingPathComponent(".gemini/antigravity")
    }
    private static var logFolder: URL { antigravityFolder.appendingPathComponent("log") }
    private static var daemonFolder: URL { antigravityFolder.appendingPathComponent("daemon") }

    private struct HubFile: Decodable { let pid: Int32?; let httpPort: Int?; let csrfToken: String? }

    /// Port and token from the helper's discovery files, newest first, skipping files left by helpers that have quit.
    private static func hubEndpoints() -> [(port: Int, token: String)] {
        let files = (try? FileManager.default.contentsOfDirectory(at: daemonFolder,
                                                                  includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        func modified(_ url: URL) -> Date {
            (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
        }
        return files.filter { $0.lastPathComponent.hasPrefix("hub_") && $0.pathExtension == "json" }
            .sorted { modified($0) > modified($1) }
            .compactMap { url in
                guard let data = try? Data(contentsOf: url), data.count < 4096,
                      let hub = try? JSONDecoder().decode(HubFile.self, from: data),
                      let port = hub.httpPort, let token = hub.csrfToken, !token.isEmpty else { return nil }
                // kill(pid, 0) only checks the process exists; it sends nothing.
                if let pid = hub.pid, pid > 0, kill(pid, 0) != 0, errno == ESRCH { return nil }
                return (port, token)
            }
    }

    /// Ports the helper said it listens on, newest log first. That line is near the top, so only the start is read.
    private static func candidatePorts() -> [Int] {
        let files = (try? FileManager.default.contentsOfDirectory(at: logFolder, includingPropertiesForKeys: nil)) ?? []
        let logs = files.filter { $0.lastPathComponent.hasPrefix("cli-") }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
            .prefix(5)
        var ports: [Int] = []
        for log in logs {
            guard let handle = try? FileHandle(forReadingFrom: log) else { continue }
            defer { try? handle.close() }
            guard let head = try? handle.read(upToCount: 64 * 1024) else { continue }
            for match in String(decoding: head, as: UTF8.self)
                .matches(of: /listening on random port at (\d+) for HTTP$/.anchorsMatchLineEndings()) {
                if let port = Int(match.1), !ports.contains(port) { ports.append(port) }
            }
        }
        return ports
    }

    /// Returns the raw quota summary JSON (see `UsageSnapshot.geminiApp`).
    static func fetchBody() async throws -> String {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 5
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        var sawHub = false
        for (port, token) in hubEndpoints() {
            sawHub = true
            if let body = try await quota(session, port: port, token: token) { return body }
        }
        // Older helpers: port from the log, token from the home page.
        for port in candidatePorts() {
            guard let (page, _) = try? await session.data(from: URL(string: "http://127.0.0.1:\(port)")!),
                  let html = String(data: page, encoding: .utf8),
                  let token = html.firstMatch(of: /"csrfToken":"([^"]+)"/)?.1 else { continue }
            if let body = try await quota(session, port: port, token: String(token)) { return body }
        }
        // A discovery file but no answer: the helper is there but refused us (e.g. it changed how it signs requests).
        throw sawHub ? UsageError.appRefused : UsageError.appNotRunning
    }

    /// One quota call. Nil when nothing answers on that port (try the next); throws for answers that mean an error.
    private static func quota(_ session: URLSession, port: Int, token: String) async throws -> String? {
        let base = URL(string: "http://127.0.0.1:\(port)")!
        var request = URLRequest(url: base.appendingPathComponent(
            "exa.language_server_pb.LanguageServerService/RetrieveUserQuotaSummary"))
        request.httpMethod = "POST"
        request.httpBody = Data("{}".utf8)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("1", forHTTPHeaderField: "Connect-Protocol-Version")
        request.setValue(token, forHTTPHeaderField: "x-codeium-csrf-token")
        guard let (data, response) = try? await session.data(for: request) else { return nil }
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200: return String(decoding: data, as: UTF8.self)
        // 401 from the helper means it rejected the token (not that the Google account is signed out).
        case 401, 403: return nil
        case 429: throw UsageError.rateLimited
        case let code: throw UsageError.http(code)
        }
    }
}

extension UsageSnapshot {
    private struct AppBucket: Decodable { let window: String?; let remainingFraction: Double?; let resetTime: Date? }
    private struct AppGroup: Decodable { let displayName: String; let buckets: [AppBucket]? }
    private struct AppSummary: Decodable {
        struct Response: Decodable { let groups: [AppGroup]? }
        let response: Response?
    }

    /// Reads the Gemini app's quota summary. Each group (e.g. "Gemini Models") has a 5-hour and/or weekly limit;
    /// `group` picks which drives the rings (the first when nil or unknown). Nil when `data` came from the website.
    static func geminiApp(_ data: Data, group: String? = nil) throws -> UsageSnapshot? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .flexibleISO8601
        guard let response = (try? decoder.decode(AppSummary.self, from: data))?.response else { return nil }
        let groups: [LimitGroup] = (response.groups ?? []).compactMap { group in
            let rows = (group.buckets ?? []).compactMap { bucket -> LimitRow? in
                // Zero is left out of the JSON, so a used-up limit has a reset time but no remaining fraction.
                guard bucket.remainingFraction != nil || bucket.resetTime != nil else { return nil }
                let weekly = bucket.window == "weekly", fiveHour = bucket.window == "5h"
                return LimitRow(title: weekly ? "Weekly limit" : fiveHour ? "5-hour limit" : bucket.window ?? "Limit",
                                percent: (1 - (bucket.remainingFraction ?? 0)) * 100, resetsAt: bucket.resetTime,
                                windowSeconds: weekly ? 7 * 86_400 : fiveHour ? 5 * 3600 : nil)
            }
            // Short limit first, like the other services.
            return rows.isEmpty ? nil : LimitGroup(name: group.displayName,
                                                   rows: rows.sorted { ($0.windowSeconds ?? 0) < ($1.windowSeconds ?? 0) })
        }
        guard let first = groups.first else { throw UsageError.unexpected }
        let chosen = groups.first { $0.name == group } ?? first
        var snapshot = UsageSnapshot(short: chosen.rows.first { $0.windowSeconds != 7 * 86_400 },
                                     long: chosen.rows.first { $0.windowSeconds == 7 * 86_400 })
        snapshot.groups = groups
        snapshot.group = chosen.name
        return snapshot
    }
}
