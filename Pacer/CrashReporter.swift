import AppKit
import Darwin
import MachO
import MetricKit

/// Notices when Pacer crashes or stops without being quit, keeps a report on this Mac, and on the next launch asks
/// whether to email it to the developer. Nothing leaves the Mac unless the user sends the email from their own
/// Mail window. Reports hold the app and macOS versions, the crash details and the last things Pacer did (service
/// names and steps only: no account names, usage numbers, page contents or sign-in details).
///
/// Three sources:
/// 1. A signal and uncaught-exception handler that writes the crash and a backtrace to a file opened at launch.
/// 2. A "running" marker removed on a normal quit, so a force quit, hang or kill shows up as an unexpected quit.
/// 3. MetricKit crash and hang diagnostics, which macOS delivers on a later launch.
///
/// To read a report's Pacer frames, run `scripts/symbolicate.sh <report>` (needs the build's saved dSYM).
@MainActor
final class CrashReporter: NSObject, ObservableObject {
    static let shared = CrashReporter()

    /// Reports kept on this Mac, newest first, so Settings → About can send them again.
    @Published private(set) var keptReports: [URL] = []

    private let fileManager = FileManager.default
    private let folder: URL
    private var newFolder: URL { folder.appendingPathComponent("New", isDirectory: true) }
    private var keptFolder: URL { folder.appendingPathComponent("Kept", isDirectory: true) }
    private var liveCrashFile: URL { folder.appendingPathComponent("crash-in-progress.txt") }
    private var runningMarker: URL { folder.appendingPathComponent("running.txt") }
    private var breadcrumbFile: URL { folder.appendingPathComponent("breadcrumbs.txt") }
    private var crumbs: [String] = []
    private var started = false
    private let maxCrumbs = 150
    private let maxKept = 10
    private let dontAskKey = "pacer.crashReports.dontAsk"
    /// True while the "send a report?" alert is up, so a second call can't stack another alert on it.
    private var asking = false

    private override init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        folder = support.appendingPathComponent("Pacer/CrashReports", isDirectory: true)
        super.init()
    }

    // MARK: Launch

    func start() {
        guard !started else { return }
        started = true
        for dir in [folder, newFolder, keptFolder] { try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true) }

        collectPreviousSession()
        removeOldMailCopies()
        try? Self.sessionInfo().write(to: runningMarker, atomically: true, encoding: .utf8)
        installHandlers()
        MXMetricManager.shared.add(self)
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { CrashReporter.shared.quitNormally() }
        }
        refreshKept()
        note("Launched \(Self.versionText)")
        if !newReports().isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { CrashReporter.shared.askToSend() }
        }
    }

    /// Turns what the last run left behind into a report: a crash file with content means it crashed; a leftover
    /// running marker with no crash means it was force quit, hung or killed.
    private func collectPreviousSession() {
        let crashText = (try? String(contentsOf: liveCrashFile, encoding: .utf8)) ?? ""
        let previousSession = try? String(contentsOf: runningMarker, encoding: .utf8)
        let previousCrumbs = (try? String(contentsOf: breadcrumbFile, encoding: .utf8)) ?? ""
        try? fileManager.removeItem(at: breadcrumbFile)

        if !crashText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            saveReport(kind: "Crash", body: crashText, crumbs: previousCrumbs)
        } else if let previousSession, previousSession.contains("Version: \(Self.versionText)") {
            // Only for the same build: an installer replacing a running copy would otherwise look like a crash.
            saveReport(kind: "Unexpected quit", body: """
                Pacer stopped without being quit (force quit, a hang, or macOS ended it). No crash was caught.

                Previous session:
                \(previousSession)
                """, crumbs: previousCrumbs)
        }
    }

    private func quitNormally() {
        note("Quit")
        try? fileManager.removeItem(at: runningMarker)
        if crashFD >= 0 { close(crashFD); crashFD = -1 }
        try? fileManager.removeItem(at: liveCrashFile)
    }

    // MARK: Breadcrumbs

    /// Records a step in the log that goes with the next report. Don't pass account names, usage or page text.
    static func note(_ text: String) { shared.note(text) }

    func note(_ text: String) {
        crumbs.append("\(Self.timestamp.string(from: .now))  \(text)")
        if crumbs.count > maxCrumbs { crumbs.removeFirst(crumbs.count - maxCrumbs) }
        guard started else { return }
        try? crumbs.joined(separator: "\n").write(to: breadcrumbFile, atomically: true, encoding: .utf8)
    }

    // MARK: Reports

    private func saveReport(kind: String, body: String, crumbs: String) {
        let name = "Pacer-\(kind.replacingOccurrences(of: " ", with: "-"))-\(Self.fileStamp.string(from: .now))-\(UUID().uuidString.prefix(4)).txt"
        let text = """
            Pacer problem report
            Kind: \(kind)
            Saved: \(Self.timestamp.string(from: .now)) (next launch)
            Now running: \(Self.versionText)

            \(body.trimmingCharacters(in: .whitespacesAndNewlines))

            Last things Pacer did (oldest first):
            \(crumbs.isEmpty ? "(none recorded)" : crumbs)

            """
        try? text.write(to: newFolder.appendingPathComponent(name), atomically: true, encoding: .utf8)
        trimReports()
        refreshKept()
    }

    private func reports(in dir: URL) -> [URL] {
        let files = (try? fileManager.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return files.filter { $0.pathExtension == "txt" || $0.pathExtension == "json" }
            .sorted { modified($0) > modified($1) }
    }

    private func modified(_ url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
    }

    private func newReports() -> [URL] { reports(in: newFolder) }

    /// Moves reports that have been asked about into Kept, and keeps only the newest few.
    private func keep(_ urls: [URL]) {
        for url in urls {
            let target = keptFolder.appendingPathComponent(url.lastPathComponent)
            try? fileManager.removeItem(at: target)
            try? fileManager.moveItem(at: url, to: target)
        }
        trimReports()
        refreshKept()
    }

    /// Every report on this Mac, new and kept together, newest first.
    private func allReports() -> [URL] {
        (reports(in: keptFolder) + newReports()).sorted { modified($0) > modified($1) }
    }

    /// Keeps at most `maxKept` reports in total (New and Kept together), deleting the oldest.
    private func trimReports() {
        for old in allReports().dropFirst(maxKept) { try? fileManager.removeItem(at: old) }
    }

    private func refreshKept() { keptReports = allReports() }

    /// Deletes every saved report and the step log (part of Delete my data).
    func eraseReports() {
        for url in allReports() { try? fileManager.removeItem(at: url) }
        removeOldMailCopies(all: true)
        crumbs = []
        try? fileManager.removeItem(at: breadcrumbFile)
        refreshKept()
    }

    // MARK: Asking and sending

    private func askToSend() {
        guard !asking else { return }
        let pending = newReports()
        guard !pending.isEmpty else { return }
        if UserDefaults.standard.bool(forKey: dontAskKey) { keep(pending); return }
        asking = true
        defer { asking = false }

        let crashed = pending.contains { $0.lastPathComponent.hasPrefix("Pacer-Crash") || $0.pathExtension == "json" }
        let alert = NSAlert()
        alert.messageText = crashed ? "Pacer quit unexpectedly" : "Pacer stopped unexpectedly last time"
        alert.informativeText = """
            Pacer saved a report about what happened. Sending it to the developer helps get it fixed.

            It has the app and macOS versions, the crash details and the last steps Pacer took. It doesn't include your accounts, usage or sign-in details. You'll see the email in Mail before anything is sent.
            """
        alert.addButton(withTitle: "Send Report…")
        alert.addButton(withTitle: "Don't Send")
        alert.showsSuppressionButton = true
        alert.suppressionButton?.title = "Don't ask again (reports stay in Settings → About)"
        NSApp.activate(ignoringOtherApps: true)
        let response = alert.runModal()
        if alert.suppressionButton?.state == .on { UserDefaults.standard.set(true, forKey: dontAskKey) }
        if response == .alertFirstButtonReturn { send(pending) }
        keep(pending)
    }

    /// Opens an email to the developer with the reports attached. Settings → About uses this to send kept reports.
    func sendKeptReports() { send(Array(keptReports.prefix(5))) }

    /// Folder in the temporary directory that holds the copies Mail attaches (see `send`).
    private var mailCopiesRoot: URL { fileManager.temporaryDirectory.appendingPathComponent("PacerReportCopies", isDirectory: true) }

    /// Deletes copies made for Mail earlier. Mail reads the attachment when the message is sent, which can be long
    /// after the copy was made, so only copies over a day old go (all of them when `all` is true).
    private func removeOldMailCopies(all: Bool = false) {
        let dirs = (try? fileManager.contentsOfDirectory(at: mailCopiesRoot, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for dir in dirs where all || Date.now.timeIntervalSince(modified(dir)) > 86_400 { try? fileManager.removeItem(at: dir) }
    }

    /// Copies of the reports in a fresh temporary folder, so moving or pruning the originals can't pull a file out
    /// from under Mail while it is still composing or sending the message.
    private func copiesForMail(_ urls: [URL]) -> [URL] {
        let dir = mailCopiesRoot.appendingPathComponent(UUID().uuidString, isDirectory: true)
        guard (try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)) != nil else { return urls }
        return urls.map { url in
            let copy = dir.appendingPathComponent(url.lastPathComponent)
            return (try? fileManager.copyItem(at: url, to: copy)) != nil ? copy : url
        }
    }

    private func send(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        let urls = copiesForMail(urls)
        let subject = "Pacer problem report – \(Self.versionText)"
        let intro = "Here's the Pacer problem report (attached). Anything you were doing when it happened:\n\n\n"
        if let mail = NSSharingService(named: .composeEmail) {
            mail.recipients = [AboutSection.supportEmail]
            mail.subject = subject
            let items: [Any] = [intro] + urls
            if mail.canPerform(withItems: items) {
                NSApp.activate(ignoringOtherApps: true)
                mail.perform(withItems: items)
                return
            }
        }
        // No Mail account: put the report on the clipboard and open a plain email to paste it into.
        let text = urls.compactMap { try? String(contentsOf: $0, encoding: .utf8) }.joined(separator: "\n\n=====\n\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = AboutSection.supportEmail
        parts.queryItems = [URLQueryItem(name: "subject", value: subject),
                            URLQueryItem(name: "body", value: "The report is on your clipboard. Paste it here:\n\n")]
        if let url = parts.url { NSWorkspace.shared.open(url) }
        let alert = NSAlert()
        alert.messageText = "Report copied"
        alert.informativeText = "Pacer couldn't attach the report, so it's on your clipboard. Paste it into the email and send it to \(AboutSection.supportEmail)."
        alert.runModal()
    }

    // MARK: Crash handlers

    private func installHandlers() {
        // A fresh, empty file each launch; the handlers append to it only if Pacer crashes.
        crashFD = open(liveCrashFile.path, O_WRONLY | O_CREAT | O_TRUNC | O_APPEND, 0o644)
        guard crashFD >= 0 else { return }

        let header = Self.sessionInfo() + "Pacer image: \(Self.mainImage().uuid) at \(String(format: "0x%lx", Self.mainImage().load))\n"
        crashHeader = strdup(header)
        crashHeaderLength = strlen(crashHeader!)
        crashFrames = .allocate(capacity: Int(maxFrames))
        crashHex = .allocate(capacity: 20)

        // Its own stack, so a stack overflow can still be written down. Known limit: sigaltstack is per thread, and
        // this runs on the main thread only. A stack overflow on a background thread has no spare stack for the
        // handler, so macOS ends the app without it writing details (the leftover running marker still produces an
        // "Unexpected quit" report on the next launch).
        let altSize = 64 * 1024
        var alt = stack_t(ss_sp: UnsafeMutableRawPointer.allocate(byteCount: altSize, alignment: 16), ss_size: altSize, ss_flags: 0)
        sigaltstack(&alt, nil)

        previousActions = .allocate(capacity: Int(NSIG))
        previousActions!.initialize(repeating: sigaction(), count: Int(NSIG))
        for sig in [SIGSEGV, SIGBUS, SIGILL, SIGFPE, SIGTRAP, SIGABRT, SIGSYS] {
            var action = sigaction()
            action.__sigaction_u.__sa_sigaction = crashSignalHandler
            action.sa_flags = SA_SIGINFO | SA_ONSTACK
            sigemptyset(&action.sa_mask)
            sigaction(sig, &action, previousActions! + Int(sig))
        }

        previousExceptionHandler = NSGetUncaughtExceptionHandler()
        NSSetUncaughtExceptionHandler { exception in
            writeCrashHeaderOnce()
            let text = "\n--- Uncaught exception: \(exception.name.rawValue)\nReason: \(exception.reason ?? "(none)")\n"
                + exception.callStackSymbols.joined(separator: "\n") + "\n"
            text.withCString { _ = write(crashFD, $0, strlen($0)) }
            previousExceptionHandler?(exception)
        }
    }

    // MARK: Helpers

    static var versionText: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
    }

    private static func sessionInfo() -> String {
        var size = 0
        sysctlbyname("hw.model", nil, &size, nil, 0)
        var model = [CChar](repeating: 0, count: max(size, 1))
        sysctlbyname("hw.model", &model, &size, nil, 0)
        #if arch(arm64)
        let arch = "arm64"
        #else
        let arch = "x86_64"
        #endif
        return """
            Version: \(versionText)
            macOS: \(ProcessInfo.processInfo.operatingSystemVersionString)
            Mac: \(String(cString: model)) (\(arch))
            Launched: \(timestamp.string(from: .now))

            """
    }

    /// The UUID and load address of Pacer's own binary, which `atos` needs to turn addresses into function names.
    private static func mainImage() -> (uuid: String, load: UInt) {
        let exe = Bundle.main.executableURL?.resolvingSymlinksInPath().path ?? ""
        for i in 0..<_dyld_image_count() {
            guard let header = _dyld_get_image_header(i), let name = _dyld_get_image_name(i),
                  URL(fileURLWithPath: String(cString: name)).resolvingSymlinksInPath().path == exe else { continue }
            var cmd = UnsafeRawPointer(header).advanced(by: MemoryLayout<mach_header_64>.size)
            for _ in 0..<header.pointee.ncmds {
                let command = cmd.assumingMemoryBound(to: load_command.self).pointee
                if command.cmd == LC_UUID {
                    let uuid = UUID(uuid: cmd.assumingMemoryBound(to: uuid_command.self).pointee.uuid).uuidString
                    return (uuid, UInt(bitPattern: header))
                }
                cmd = cmd.advanced(by: Int(command.cmdsize))
            }
            return ("unknown", UInt(bitPattern: header))
        }
        return ("unknown", 0)
    }

    private static let timestamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss ZZZZZ"
        return f
    }()

    private static let fileStamp: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd-HHmmss"
        return f
    }()
}

// MARK: MetricKit

extension CrashReporter: MXMetricManagerSubscriber {
    /// macOS delivers these on a launch after the problem, often while Pacer is in use. They are only saved here;
    /// the "send a report?" question waits for the next launch (see `start`), so it never pops up mid-use.
    nonisolated func didReceive(_ payloads: [MXDiagnosticPayload]) {
        struct Diagnostic: Sendable { let kind: String; let text: String; let from: Date; let to: Date }
        var found: [Diagnostic] = []
        for payload in payloads {
            let crashes = !(payload.crashDiagnostics ?? []).isEmpty
            let hangs = !(payload.hangDiagnostics ?? []).isEmpty
            guard crashes || hangs, let text = String(data: payload.jsonRepresentation(), encoding: .utf8) else { continue }
            let kind = crashes && hangs ? "Crash and hang (macOS diagnostic)"
                : crashes ? "Crash (macOS diagnostic)" : "Hang (macOS diagnostic)"
            found.append(Diagnostic(kind: kind, text: text, from: payload.timeStampBegin, to: payload.timeStampEnd))
        }
        guard !found.isEmpty else { return }
        Task { @MainActor in
            let reporter = CrashReporter.shared
            for item in found {
                // Pacer's own handler already wrote this crash down: don't make a second report for it.
                if item.kind.hasPrefix("Crash"), reporter.hasOwnCrashReport(from: item.from.addingTimeInterval(-3600),
                                                                            to: item.to.addingTimeInterval(6 * 3600)) { continue }
                reporter.saveReport(kind: item.kind, body: "macOS diagnostic report (JSON):\n\(item.text)", crumbs: "")
            }
        }
    }

    /// Whether Pacer's own signal handler saved a crash report between these times.
    fileprivate func hasOwnCrashReport(from: Date, to: Date) -> Bool {
        allReports().contains { url in
            let name = url.lastPathComponent
            let saved = modified(url)
            return name.hasPrefix("Pacer-Crash-") && !name.contains("macOS") && saved >= from && saved <= to
        }
    }
}

// MARK: Signal-handler state
// Set up once at launch so the handler only reads memory and calls write(), which is safe inside a signal handler.

private let maxFrames: Int32 = 128
private nonisolated(unsafe) var crashFD: Int32 = -1
private nonisolated(unsafe) var crashHeader: UnsafeMutablePointer<CChar>?
private nonisolated(unsafe) var crashHeaderLength = 0
private nonisolated(unsafe) var crashHeaderWritten = false
private nonisolated(unsafe) var crashFrames: UnsafeMutablePointer<UnsafeMutableRawPointer?>?
private nonisolated(unsafe) var crashHex: UnsafeMutablePointer<UInt8>?
private nonisolated(unsafe) var previousActions: UnsafeMutablePointer<sigaction>?
private nonisolated(unsafe) var previousExceptionHandler: (@convention(c) (NSException) -> Void)?

private func writeStatic(_ text: StaticString) {
    _ = write(crashFD, text.utf8Start, text.utf8CodeUnitCount)
}

private func writeHex(_ value: UInt) {
    guard let buffer = crashHex else { return }
    let digits: StaticString = "0123456789abcdef"
    var count = 0
    var v = value
    repeat {
        buffer[17 - count] = digits.utf8Start[Int(v & 0xf)]
        v >>= 4
        count += 1
    } while v != 0 && count < 16
    buffer[17 - count] = UInt8(ascii: "x")
    buffer[16 - count] = UInt8(ascii: "0")
    _ = write(crashFD, buffer + (16 - count), count + 2)
}

private func writeCrashHeaderOnce() {
    guard !crashHeaderWritten, let header = crashHeader else { return }
    crashHeaderWritten = true
    _ = write(crashFD, header, crashHeaderLength)
}

private func signalName(_ sig: Int32) -> StaticString {
    switch sig {
    case SIGSEGV: return "SIGSEGV (bad memory access)"
    case SIGBUS: return "SIGBUS (bad memory access)"
    case SIGILL: return "SIGILL (illegal instruction)"
    case SIGFPE: return "SIGFPE (arithmetic error)"
    case SIGTRAP: return "SIGTRAP (Swift runtime error, e.g. force unwrap of nil, index out of range)"
    case SIGABRT: return "SIGABRT (abort)"
    case SIGSYS: return "SIGSYS (bad system call)"
    default: return "signal"
    }
}

private func crashSignalHandler(_ sig: Int32, _ info: UnsafeMutablePointer<__siginfo>?, _ context: UnsafeMutableRawPointer?) {
    if crashFD >= 0 {
        writeCrashHeaderOnce()
        writeStatic("\n--- Signal: ")
        writeStatic(signalName(sig))
        writeStatic("\nFault address: ")
        writeHex(UInt(bitPattern: info?.pointee.si_addr))
        // The exact instruction that crashed; the backtrace below starts one frame above it.
        if let uc = context?.assumingMemoryBound(to: ucontext_t.self).pointee, let mc = uc.uc_mcontext {
            writeStatic("\nCrashed at: ")
            #if arch(arm64)
            writeHex(UInt(mc.pointee.__ss.__pc))
            #else
            writeHex(UInt(mc.pointee.__ss.__rip))
            #endif
        }
        writeStatic("\nThread: ")
        writeStatic(pthread_main_np() != 0 ? "main" : "background")
        writeStatic("\nBacktrace:\n")
        if let frames = crashFrames {
            let count = backtrace(frames, maxFrames)
            backtrace_symbols_fd(frames, count, crashFD)
        }
        fsync(crashFD)
    }
    // Hand the signal back to macOS so it still ends the app and writes its own crash log: restore the old handler
    // (normally the default one), then send the same signal again. Always re-sending covers raise(), pthread_kill(),
    // kill() and abort() too. Returning instead would only work for a real fault, which happens again when the
    // instruction re-runs, and macOS can't tell a sent SIGSEGV from a real one (si_code is a fault code for both).
    if let previous = previousActions { sigaction(sig, previous + Int(sig), nil) }
    // The signal is blocked while its handler runs; unblock it so the re-sent signal takes effect at once.
    var unblock = sigset_t()
    sigemptyset(&unblock)
    sigaddset(&unblock, sig)
    sigprocmask(SIG_UNBLOCK, &unblock, nil)
    raise(sig)
}
