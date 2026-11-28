import AppKit
import ServiceManagement

/// macOS storage cleanup ends Pacer without a normal quit when the disk is nearly full. While Pacer runs, a background
/// agent checks every minute and reopens it if it vanished. A normal quit removes the agent first, so a quit stays quit.
@MainActor enum Relauncher {
    private static var agent: SMAppService { .agent(plistName: "com.joshbrawley.pacer.relaunch.plist") }

    static func start() {
        if agent.status == .notRegistered {
            do { try agent.register() } catch { CrashReporter.note("Relaunch agent not registered: \(error.localizedDescription)") }
        }
        CrashReporter.note("Relaunch agent status \(agent.status.rawValue)")
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            try? SMAppService.agent(plistName: "com.joshbrawley.pacer.relaunch.plist").unregister()
        }
    }
}
