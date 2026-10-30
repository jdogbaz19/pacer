import AppKit

/// Reads plan usage from the Gemini Mac app. The app runs a local helper (Antigravity's "agy") that serves its
/// own quota call on a random localhost port; the port is in the helper's log and the CSRF token is in its home page.
enum GeminiAppQuota {
    static let bundleID = "com.google.GeminiMacOS"

    static func open() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    /// The real home folder (inside the sandbox, NSHomeDirectory() is the app's container).
    private static var logFolder: URL {
        let home = getpwuid(getuid()).flatMap { $0.pointee.pw_dir.map { String(cString: $0) } } ?? NSHomeDirectory()
        return URL(fileURLWithPath: home).appendingPathComponent(".gemini/antigravity/log")
    }

    /// Ports the helper said it listens on, newest log first.
    private static func candidatePorts() -> [Int] {
        let files = (try? FileManager.default.contentsOfDirectory(at: logFolder, includingPropertiesForKeys: nil)) ?? []
        let logs = files.filter { $0.lastPathComponent.hasPrefix("cli-") }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
            .prefix(5)
        var ports: [Int] = []
        for log in logs {
            guard let text = try? String(contentsOf: log, encoding: .utf8) else { continue }
            for match in text.matches(of: /listening on random port at (\d+) for HTTP$/.anchorsMatchLineEndings()) {
                if let port = Int(match.1), !ports.contains(port) { ports.append(port) }
            }
        }
        return ports
    }

    /// Returns the raw quota summary JSON.
    static func fetchBody() async throws -> String {
        let session = URLSession(configuration: .ephemeral)
        for port in candidatePorts() {
            let base = URL(string: "http://127.0.0.1:\(port)")!
            guard let (page, _) = try? await session.data(from: base),
                  let html = String(data: page, encoding: .utf8),
                  let token = html.firstMatch(of: /"csrfToken":"([^"]+)"/)?.1 else { continue }

            var request = URLRequest(url: base.appendingPathComponent(
                "exa.language_server_pb.LanguageServerService/RetrieveUserQuotaSummary"))
            request.httpMethod = "POST"
            request.httpBody = Data("{}".utf8)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("1", forHTTPHeaderField: "Connect-Protocol-Version")
            request.setValue(String(token), forHTTPHeaderField: "x-codeium-csrf-token")
            guard let (data, response) = try? await session.data(for: request) else { continue }
            switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
            case 200: return String(decoding: data, as: UTF8.self)
            case 401, 403: throw UsageError.signedOut
            case 429: throw UsageError.rateLimited
            case let code: throw UsageError.http(code)
            }
        }
        throw UsageError.appNotRunning
    }
}

extension UsageSnapshot {
    private struct AppBucket: Decodable { let window: String?; let remainingFraction: Double?; let resetTime: Date? }
    private struct AppGroup: Decodable { let displayName: String; let buckets: [AppBucket]? }
    private struct AppSummary: Decodable {
        struct Response: Decodable { let groups: [AppGroup]? }
        let response: Response?
    }

    /// Each quota group (e.g. "Gemini Models") has a 5-hour and/or weekly limit; `group` picks which drives the rings.
    static func geminiApp(_ data: Data, group: String? = nil) throws -> UsageSnapshot {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let summary = try? decoder.decode(AppSummary.self, from: data) else { throw UsageError.unexpected }
        let groups: [LimitGroup] = (summary.response?.groups ?? []).compactMap { group in
            let rows = (group.buckets ?? []).compactMap { bucket -> LimitRow? in
                guard let remaining = bucket.remainingFraction else { return nil }
                let weekly = bucket.window == "weekly"
                return LimitRow(title: weekly ? "Weekly limit" : bucket.window == "5h" ? "5-hour limit" : bucket.window ?? "Limit",
                                percent: (1 - remaining) * 100, resetsAt: bucket.resetTime,
                                windowSeconds: weekly ? 7 * 86_400 : bucket.window == "5h" ? 5 * 3600 : nil)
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
