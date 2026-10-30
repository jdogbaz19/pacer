import AppKit
import Foundation
import SwiftUI
import ServiceManagement
import UserNotifications
import WidgetKit

enum MenuBarWindow: String, CaseIterable, Identifiable {
    case short, long
    var id: String { rawValue }
    var label: String { self == .short ? "5-hour" : "7-day" }
}

struct AccountState {
    var usage: UsageSnapshot?
    var lastUpdated: Date?
    var errorMessage: String?
    var signedOut = false
    var nextFetch = Date.distantPast
    var idleStreak = 0   // consecutive checks where usage didn't move
    var lastMoved = Date.distantPast
}

@MainActor
final class UsageStore: ObservableObject {
    @Published private(set) var accounts: [Account]
    @Published private(set) var states: [UUID: AccountState] = [:]
    @Published private(set) var historySamples: [HistorySample]
    @Published var selectedID: UUID? {
        didSet { UserDefaults.standard.set(selectedID?.uuidString, forKey: AccountStorage.selectedKey) }
    }
    @Published var now = Date()
    @Published var launchAtLogin = SMAppService.mainApp.status == .enabled
    @Published var showsCountdown = UserDefaults.standard.bool(forKey: "pacer.showsCountdown") {
        didSet { UserDefaults.standard.set(showsCountdown, forKey: "pacer.showsCountdown") }
    }
    @Published var showsSessionPercent = UserDefaults.standard.bool(forKey: "pacer.showsSessionPercent") {
        didSet { UserDefaults.standard.set(showsSessionPercent, forKey: "pacer.showsSessionPercent") }
    }
    /// Which limit the menu bar text (percent and reset time) is about.
    @Published var menuBarWindow = MenuBarWindow(rawValue: UserDefaults.standard.string(forKey: "pacer.menuBarWindow") ?? "") ?? .short {
        didSet { UserDefaults.standard.set(menuBarWindow.rawValue, forKey: "pacer.menuBarWindow") }
    }
    @Published var menuBarShowsHighest = UserDefaults.standard.bool(forKey: "pacer.showsHighest") {
        didSet { UserDefaults.standard.set(menuBarShowsHighest, forKey: "pacer.showsHighest") }
    }
    /// Glow rings and show a red dot in the menu bar when an account is at 85% or more.
    @Published var pulseNearLimit = UserDefaults.standard.object(forKey: "pacer.pulseNearLimit") as? Bool ?? true {
        didSet { UserDefaults.standard.set(pulseNearLimit, forKey: "pacer.pulseNearLimit") }
    }
    /// Alert and ring-color settings are kept separately for each service.
    @Published private(set) var alertSettings = AlertSettings.loadAll()
    @Published private(set) var palettes = RingPaletteStorage.load()

    /// Check every 15 seconds while usage is moving (the AI is working; every minute for Gemini), then every
    /// minute, then back off one step per unchanged check.
    private let activeInterval: TimeInterval = 15
    private let pageActiveInterval: TimeInterval = 60
    private let activeWindow: TimeInterval = 2 * 60
    private let refreshSteps: [TimeInterval] = [60, 120, 300, 600, 900]
    private let backoffInterval: TimeInterval = 30 * 60
    private var sessions: [UUID: WebSession] = [:]
    private var bodies: [UUID: String] = [:]
    private var fetching: Set<UUID> = []
    private var prompted: Set<UUID> = []
    private var refetch: Set<UUID> = []
    private var notified = Set(UserDefaults.standard.stringArray(forKey: "pacer.notified") ?? [])
    private var ticker: Timer?

    init() {
        let loaded = AccountStorage.load()
        accounts = loaded
        historySamples = HistoryStore.load()
        let saved = UserDefaults.standard.string(forKey: AccountStorage.selectedKey).flatMap(UUID.init)
        selectedID = loaded.first { $0.id == saved }?.id ?? loaded.first?.id
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        ticker = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        tick()
    }

    // MARK: Per-service settings

    func alerts(for provider: Provider) -> AlertSettings { alertSettings[provider.rawValue] ?? AlertSettings() }
    func palette(for provider: Provider) -> RingPalette { palettes[provider.rawValue] ?? RingPalette() }

    func alertsBinding(_ provider: Provider) -> Binding<AlertSettings> {
        Binding(get: { self.alerts(for: provider) }, set: {
            self.alertSettings[provider.rawValue] = $0
            AlertSettings.saveAll(self.alertSettings)
        })
    }

    func paletteBinding(_ provider: Provider) -> Binding<RingPalette> {
        Binding(get: { self.palette(for: provider) }, set: {
            self.palettes[provider.rawValue] = $0
            RingPaletteStorage.save(self.palettes)
            self.shareWithWidget()
        })
    }

    // MARK: Derived

    var selected: Account? { accounts.first { $0.id == selectedID } ?? accounts.first }
    func state(_ id: UUID) -> AccountState { states[id] ?? AccountState() }
    var selectedState: AccountState { selected.map { state($0.id) } ?? AccountState() }

    /// The account the menu bar icon reflects.
    var displayedAccount: Account? {
        guard menuBarShowsHighest else { return selected }
        return accounts.max { peak(of: $0) < peak(of: $1) } ?? selected
    }

    private func peak(of account: Account) -> Double {
        let usage = state(account.id).usage
        return [usage?.short, usage?.long].compactMap { $0?.percent }.max() ?? -1
    }

    var displayedUsage: UsageSnapshot? { displayedAccount.flatMap { state($0.id).usage } }

    func isNearLimit(_ account: Account) -> Bool { !state(account.id).signedOut && peak(of: account) >= 85 }

    var ringImage: NSImage {
        RingIcon.image(outer: displayedUsage?.short?.percent, inner: displayedUsage?.long?.percent,
                       palette: displayedAccount.map { palette(for: $0.provider) } ?? RingPalette(),
                       alert: pulseNearLimit && accounts.contains(where: isNearLimit))
    }

    /// The limit the menu bar text describes: the chosen window, or the other one when the service lacks it.
    private var menuBarRow: LimitRow? {
        menuBarWindow == .long ? displayedUsage?.long ?? displayedUsage?.short : displayedUsage?.primary
    }

    /// The menu bar limit's percentage, e.g. "42%". Claude only; nil for other services.
    var sessionPercent: String? {
        guard displayedAccount?.provider == .claude, let row = menuBarRow else { return nil }
        return "\(Int(row.percent.rounded()))%"
    }

    /// Time left until the menu bar limit resets, e.g. "2h 14m". Nil when there's no active window.
    var resetCountdown: String? {
        guard let reset = menuBarRow?.resetsAt else { return nil }
        return Self.countdown(until: reset, from: now)
    }

    static func countdown(until reset: Date, from now: Date) -> String {
        let minutes = Int((reset.timeIntervalSince(now) / 60).rounded(.up))
        guard minutes > 0 else { return "resetting" }
        let (days, hours, mins) = (minutes / 1440, minutes % 1440 / 60, minutes % 60)
        if days > 0 { return "\(days)d \(hours)h" }
        if hours > 0 { return "\(hours)h \(mins)m" }
        return "\(mins)m"
    }

    // MARK: Refreshing

    private func tick() {
        now = .now
        for account in accounts where !fetching.contains(account.id) && state(account.id).nextFetch <= now {
            Task { await refresh(account) }
        }
    }

    func refreshNow() {
        for account in accounts { states[account.id, default: AccountState()].nextFetch = .distantPast }
        tick()
    }

    private func refreshSoon(_ id: UUID) {
        guard accounts.contains(where: { $0.id == id }) else { return }
        if fetching.contains(id) {
            refetch.insert(id)   // a check is already running; run another when it ends
        } else {
            states[id, default: AccountState()].nextFetch = .distantPast
            tick()
        }
    }

    private func session(for account: Account) -> WebSession {
        if let existing = sessions[account.id] { return existing }
        let created = WebSession(account: account)
        // When a sign-in page finishes loading (e.g. you just logged in), check right away instead of waiting.
        let id = account.id
        created.onPageLoad = { [weak self] in self?.refreshSoon(id) }
        sessions[id] = created
        return created
    }

    private func refresh(_ account: Account) async {
        guard fetching.insert(account.id).inserted else { return }
        defer {
            fetching.remove(account.id)
            if refetch.remove(account.id) != nil { states[account.id, default: AccountState()].nextFetch = .distantPast }
        }
        let session = session(for: account)
        var state = self.state(account.id)
        let previous = state.usage
        do {
            let body = try await session.fetchUsageBody()
            let result = try UsageSnapshot.parse(account.provider, body: body, group: accounts.first { $0.id == account.id }?.geminiGroup)
            bodies[account.id] = body
            state.usage = result
            state.lastUpdated = .now
            state.errorMessage = nil
            if state.signedOut || session.isSignInVisible { session.hideSignIn() }
            state.signedOut = false
            let moved = previous.map { Self.percents($0) != Self.percents(result) } ?? true
            // Usage moves in whole percents, so a few unchanged checks in a row are normal while the AI works.
            // Keep checking quickly until it has been still for a couple of minutes.
            if moved, previous != nil { state.lastMoved = .now }
            let active = Date.now.timeIntervalSince(state.lastMoved) < activeWindow
            state.idleStreak = moved || active ? 0 : min(state.idleStreak + 1, refreshSteps.count - 1)
            // Gemini reloads its whole web app on each check, so it doesn't follow along as fast.
            let fast = account.provider.spec.pageURL == nil ? activeInterval : pageActiveInterval
            state.nextFetch = .now.addingTimeInterval(active ? fast : refreshSteps[state.idleStreak])
            states[account.id] = state
            record(account, result)
            notify(account, previous: previous, current: result)
        } catch {
            let usageError = error as? UsageError
            state.errorMessage = usageError?.message(for: account.provider) ?? "Couldn't load usage"
            state.nextFetch = .now.addingTimeInterval(120)
            switch usageError {
            case .rateLimited: state.nextFetch = .now.addingTimeInterval(backoffInterval)
            case .signedOut, .challenge:
                state.usage = nil
                state.signedOut = true
                // Only the selected account opens its sign-in window on its own.
                if account.id == selectedID, !session.isSignInVisible, prompted.insert(account.id).inserted {
                    session.showSignIn()
                }
                // Poll quickly while the user signs in; with the window closed, just check now and then.
                state.nextFetch = .now.addingTimeInterval(session.isSignInVisible ? 2 : 60)
            default: break
            }
            states[account.id] = state
        }
        shareWithWidget()
    }

    private static func percents(_ usage: UsageSnapshot) -> [Double] { usage.rows.map(\.percent) }

    private func record(_ account: Account, _ usage: UsageSnapshot) {
        let sample = HistorySample(t: Date.now.timeIntervalSince1970, account: account.id,
                                   short: usage.short?.percent, long: usage.long?.percent)
        historySamples = HistoryStore.appending(historySamples, sample)
        HistoryStore.save(historySamples)
    }

    private func notify(_ account: Account, previous: UsageSnapshot?, current: UsageSnapshot) {
        let alerts = AlertEngine.alerts(label: account.label, accountID: account.id, previous: previous, current: current,
                                        settings: alerts(for: account.provider), now: .now, notified: &notified)
        UserDefaults.standard.set(Array(notified), forKey: "pacer.notified")
        for alert in alerts {
            let content = UNMutableNotificationContent()
            content.title = alert.title
            content.body = alert.body
            content.sound = .default
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: alert.id, content: content, trigger: nil))
        }
    }

    private func shareWithWidget() {
        func limit(_ row: LimitRow?) -> WidgetLimit? { row.map { WidgetLimit(title: $0.title, percent: $0.percent, resetsAt: $0.resetsAt) } }
        let payload = WidgetPayload(accounts: accounts.map { account in
            let state = state(account.id)
            return WidgetAccount(id: account.id, label: account.label, short: limit(state.usage?.short),
                                 long: limit(state.usage?.long), signedOut: state.signedOut,
                                 palette: palette(for: account.provider))
        }, updated: .now)
        guard payload != WidgetShare.read().map({ WidgetPayload(accounts: $0.accounts, updated: payload.updated) }) else { return }
        WidgetShare.write(payload)
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetShare.kind)
    }

    // MARK: Accounts

    func select(_ id: UUID) {
        selectedID = id
        if state(id).signedOut, let account = selected { signIn(account) }
    }

    func signIn(_ account: Account) {
        session(for: account).showSignIn()
    }

    func signOut(_ account: Account) {
        Task {
            await session(for: account).signOut()
            states[account.id] = AccountState(usage: nil, lastUpdated: nil, errorMessage: UsageError.signedOut.message(for: account.provider),
                                              signedOut: true, nextFetch: .now.addingTimeInterval(5))
            prompted.remove(account.id)
            shareWithWidget()
        }
    }

    /// Switches which Gemini model group is shown, using the last page read instead of loading it again.
    func setGeminiGroup(_ account: Account, to name: String) {
        guard let index = accounts.firstIndex(where: { $0.id == account.id }) else { return }
        accounts[index].geminiGroup = name
        AccountStorage.save(accounts)
        if let body = bodies[account.id], let usage = try? UsageSnapshot.parse(account.provider, body: body, group: name) {
            states[account.id, default: AccountState()].usage = usage
            shareWithWidget()
        }
    }

    func rename(_ account: Account, to name: String) {
        guard let index = accounts.firstIndex(where: { $0.id == account.id }) else { return }
        accounts[index].name = name
        AccountStorage.save(accounts)
        sessions[account.id]?.updateTitle(for: accounts[index])
        shareWithWidget()
    }

    func addAccount(provider: Provider, name: String) {
        // The first account of a service uses the app's default web storage; extra ones get their own.
        let hasDefault = accounts.contains { $0.provider == provider && $0.storeID == nil }
        let account = Account(provider: provider, name: name.trimmingCharacters(in: .whitespaces),
                              storeID: hasDefault ? UUID() : nil)
        accounts.append(account)
        AccountStorage.save(accounts)
        selectedID = account.id
        session(for: account).showSignIn()
        tick()
    }

    func removeAccount(_ account: Account) {
        let session = sessions.removeValue(forKey: account.id)
        accounts.removeAll { $0.id == account.id }
        states[account.id] = nil
        bodies[account.id] = nil
        AccountStorage.save(accounts)
        if selectedID == account.id { selectedID = accounts.first?.id }
        Task { await session?.destroy() }
        shareWithWidget()
    }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {}
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}
