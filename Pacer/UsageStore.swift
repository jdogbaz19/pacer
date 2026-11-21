import AppKit
import Foundation
import SwiftUI
import ServiceManagement
import UserNotifications
import WidgetKit

/// One ring pair in the menu bar: an account, or one model group of an account.
struct RingSlot: Identifiable {
    let account: Account
    let group: String?
    var id: String { key }
    var key: String { "\(account.id.uuidString)|\(group ?? "")" }
    var title: String { group.map { "\(account.label) · \($0)" } ?? account.label }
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
    @Published var menuBarShowsHighest = UserDefaults.standard.bool(forKey: "pacer.showsHighest") {
        didSet { UserDefaults.standard.set(menuBarShowsHighest, forKey: "pacer.showsHighest") }
    }
    /// How the menu bar item looks: rings (the original), pace bar, sparkline, pace delta or ticker.
    @Published var menuBarStyle = MenuBarStyle(rawValue: UserDefaults.standard.string(forKey: "pacer.menuBarStyle") ?? "") ?? .rings {
        didSet { UserDefaults.standard.set(menuBarStyle.rawValue, forKey: "pacer.menuBarStyle") }
    }
    /// Which ring pairs the menu bar shows, as `RingSlot.key`s. Empty means just the selected (or busiest) account.
    @Published var menuBarRingKeys = UserDefaults.standard.stringArray(forKey: "pacer.menuBarRings") ?? [] {
        didSet { UserDefaults.standard.set(menuBarRingKeys, forKey: "pacer.menuBarRings") }
    }
    /// The color chosen for each menu bar ring pair (`RingSlot.key` to hex). Shown as a small bar under the pair
    /// when more than one pair is in the menu bar, so you can tell them apart.
    @Published var menuBarRingColors = UserDefaults.standard.dictionary(forKey: "pacer.menuBarRingColors") as? [String: String] ?? [:] {
        didSet { UserDefaults.standard.set(menuBarRingColors, forKey: "pacer.menuBarRingColors") }
    }
    /// Glow rings and show a red dot in the menu bar when an account is at 85% or more.
    @Published var pulseNearLimit = UserDefaults.standard.object(forKey: "pacer.pulseNearLimit") as? Bool ?? true {
        didSet { UserDefaults.standard.set(pulseNearLimit, forKey: "pacer.pulseNearLimit") }
    }
    /// Alert and ring-color settings are kept separately for each service.
    @Published private(set) var alertSettings = AlertSettings.loadAll()
    @Published private(set) var palettes = RingPaletteStorage.load()

    /// Check every 15 seconds while usage is moving (the AI is working; every minute for Gemini's website), then
    /// every minute, then back off one step per unchanged check.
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
    /// History is saved at most about once a minute, and only when it changed.
    private var historyDirty = false
    private var lastHistorySave = Date.distantPast
    private let historySaveInterval: TimeInterval = 60
    /// A check is run this long after a limit's reset time, so the numbers refresh right after a reset.
    private let resetCheckDelay: TimeInterval = 20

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
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.flushHistory(force: true); HistoryStore.flush() }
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

    /// Every ring pair the menu bar can show: one per account, or one per model group for an account that has several.
    var ringSlots: [RingSlot] {
        accounts.flatMap { account -> [RingSlot] in
            if let groups = state(account.id).usage?.groups, groups.count > 1 {
                return groups.map { RingSlot(account: account, group: $0.name) }
            }
            return [RingSlot(account: account, group: nil)]
        }
    }

    func rings(for slot: RingSlot) -> (outer: Double?, inner: Double?) {
        guard let usage = state(slot.account.id).usage else { return (nil, nil) }
        if let name = slot.group, let group = usage.groups.first(where: { $0.name == name }) {
            return (group.short?.percent, group.long?.percent)
        }
        return (usage.short?.percent, usage.long?.percent)
    }

    /// The ring pairs the menu bar draws, in order. Always at least one: with nothing picked this is the pair for the
    /// selected (or busiest) account, which is what the menu bar showed before, and the settings list shows it ticked.
    var shownRingSlots: [RingSlot] {
        let slots = ringSlots
        let picked = slots.filter { menuBarRingKeys.contains($0.key) }
        if !picked.isEmpty { return Array(picked.prefix(Self.maxMenuBarRings)) }
        guard let account = displayedAccount else { return [] }
        let own = slots.filter { $0.account.id == account.id }
        let current = state(account.id).usage?.group
        return Array((own.first { $0.group == nil || $0.group == current } ?? own.first).map { [$0] } ?? [])
    }

    func isRingShown(_ slot: RingSlot) -> Bool { shownRingSlots.contains { $0.key == slot.key } }

    /// True for the only pair left in the menu bar, which can't be turned off.
    func isLastRing(_ slot: RingSlot) -> Bool { shownRingSlots.count <= 1 && isRingShown(slot) }

    /// Most rings the menu bar will draw; more than this risks macOS hiding the whole icon on a crowded bar.
    static let maxMenuBarRings = 5

    func setRing(_ slot: RingSlot, shown: Bool) {
        var keys = Set(shownRingSlots.map(\.key))   // turns the implicit pair into a real pick
        if shown {
            guard keys.count < Self.maxMenuBarRings else { return }
            keys.insert(slot.key)
        } else {
            guard keys.count > 1 else { return }   // at least one ring stays in the menu bar
            keys.remove(slot.key)
        }
        // Keep the chosen rings in the order the slots are listed. Picks for slots that aren't listed right now
        // (e.g. Gemini's groups before the first fetch) are kept rather than dropped.
        let current = ringSlots.map(\.key)
        menuBarRingKeys = current.filter(keys.contains) + menuBarRingKeys.filter { keys.contains($0) && !current.contains($0) }
    }

    /// Colors offered for telling menu bar rings apart. None of them is a ring level color (green, orange, red).
    static let ringTagSwatches: [(name: String, hex: String)] = [
        ("Blue", "3B82F6"), ("Purple", "A855F7"), ("Pink", "EC4899"), ("Teal", "14B8A6"), ("Yellow", "EAB308"), ("White", "E5E7EB"),
    ]

    /// The pair's chosen color, or a different default for each position in the list.
    func ringTagHex(_ slot: RingSlot) -> String {
        if let hex = menuBarRingColors[slot.key] { return hex }
        let index = ringSlots.firstIndex { $0.key == slot.key } ?? 0
        return Self.ringTagSwatches[index % Self.ringTagSwatches.count].hex
    }

    func setRingTag(_ slot: RingSlot, hex: String) { menuBarRingColors[slot.key] = hex }

    var ringImage: NSImage {
        let alert = pulseNearLimit && accounts.contains(where: isNearLimit)
        let chosen = shownRingSlots
        if !chosen.isEmpty {
            let tagged = chosen.count > 1
            return RingIcon.image(pairs: chosen.map {
                let r = rings(for: $0)
                return RingIcon.Pair(outer: r.outer, inner: r.inner, palette: palette(for: $0.account.provider),
                                     tag: tagged ? NSColor(hex: ringTagHex($0)) : nil)
            }, alert: alert)
        }
        return RingIcon.image(outer: displayedUsage?.short?.percent, inner: displayedUsage?.long?.percent,
                              palette: displayedAccount.map { palette(for: $0.provider) } ?? RingPalette(), alert: alert)
    }

    /// The limit the menu bar text describes: the one on the outer ring (the inner ring's when there is no outer one).
    private var menuBarRow: LimitRow? { displayedUsage?.primary }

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
        guard minutes > 0 else { return "now" }
        if minutes < 60 { return "\(minutes)m" }
        let (days, hours, mins) = (minutes / 1440, minutes % 1440 / 60, minutes % 60)
        if days > 0 { return "\(days)d \(hours)h" }
        return "\(hours)h \(mins)m"
    }

    // MARK: Refreshing

    private func tick() {
        now = .now
        scheduleChecksAtResets()
        flushHistory()
        for account in accounts where !fetching.contains(account.id) && state(account.id).nextFetch <= now {
            Task { await refresh(account) }
        }
    }

    /// Pulls each account's next check forward to just after its earliest upcoming reset, so a limit that has just
    /// reset shows its new numbers without waiting out the usual back-off.
    private func scheduleChecksAtResets() {
        for account in accounts {
            let state = self.state(account.id)
            guard let usage = state.usage,
                  let reset = usage.rows.compactMap(\.resetsAt).filter({ $0 > now }).min() else { continue }
            let due = reset.addingTimeInterval(resetCheckDelay)
            if state.nextFetch > due { states[account.id, default: AccountState()].nextFetch = due }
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
        guard exists(account), fetching.insert(account.id).inserted else { return }
        defer {
            fetching.remove(account.id)
            // A removed account must not get its state or a new check back.
            if refetch.remove(account.id) != nil, exists(account) { states[account.id, default: AccountState()].nextFetch = .distantPast }
        }
        let session = readsGeminiApp(account) ? nil : self.session(for: account)
        CrashReporter.note("Check \(account.provider.rawValue)\(session == nil ? " (Gemini app)" : "")")
        var state = self.state(account.id)
        let previous = state.usage
        do {
            let body = if let session { try await session.fetchUsageBody() } else { try await GeminiAppQuota.fetchBody() }
            guard exists(account) else { return }   // removed while the check ran: drop the result
            let saved = accounts.first { $0.id == account.id }
            let result = try UsageSnapshot.parse(account.provider, body: body, group: saved?.geminiGroup, rings: saved?.rings)
            bodies[account.id] = body
            state.usage = result
            state.lastUpdated = .now
            state.errorMessage = nil
            if let session, state.signedOut || session.isSignInVisible { session.hideSignIn() }
            state.signedOut = false
            prompted.remove(account.id)   // a later expiry opens the sign-in window again
            let moved = previous.map { Self.percents($0) != Self.percents(result) } ?? true
            // Usage moves in whole percents, so a few unchanged checks in a row are normal while the AI works.
            // Keep checking quickly until it has been still for a couple of minutes.
            if moved, previous != nil { state.lastMoved = .now }
            let active = Date.now.timeIntervalSince(state.lastMoved) < activeWindow
            state.idleStreak = moved || active ? 0 : min(state.idleStreak + 1, refreshSteps.count - 1)
            // Gemini's website reloads its whole web app on each check, so it doesn't follow along as fast.
            let fast = session != nil && account.provider.spec.pageURL != nil ? pageActiveInterval : activeInterval
            state.nextFetch = .now.addingTimeInterval(active ? fast : refreshSteps[state.idleStreak])
            states[account.id] = state
            record(account, result)
            notify(account, previous: previous, current: result)
        } catch {
            guard exists(account) else { return }
            let usageError = error as? UsageError
            CrashReporter.note("\(account.provider.rawValue) check failed: \(usageError.map { String(describing: $0) } ?? String(describing: type(of: error)))")
            state.errorMessage = usageError?.message(for: account.provider) ?? "Couldn't load usage"
            state.nextFetch = .now.addingTimeInterval(120)
            switch usageError {
            case .rateLimited: state.nextFetch = .now.addingTimeInterval(backoffInterval)
            case .signedOut, .challenge:
                state.usage = nil
                state.signedOut = true
                // Only the selected account opens its sign-in window on its own.
                if let session, account.id == selectedID, !session.isSignInVisible, prompted.insert(account.id).inserted {
                    session.showSignIn()
                }
                // Poll quickly while the user signs in; with the window closed, just check now and then.
                state.nextFetch = .now.addingTimeInterval(session?.isSignInVisible == true ? 2 : 60)
            case .appNotRunning, .appRefused:
                // Look again soon, so usage shows up shortly after the Gemini app opens.
                state.nextFetch = .now.addingTimeInterval(15)
            default: break
            }
            states[account.id] = state
        }
        shareWithWidget()
    }

    private static func percents(_ usage: UsageSnapshot) -> [Double] { usage.rows.map(\.percent) }

    
    private func record(_ account: Account, _ usage: UsageSnapshot) {
        let sample = HistorySample(t: Date.now.timeIntervalSince1970, account: account.id,
                                   short: usage.historyShort?.percent, long: usage.historyLong?.percent)
        let updated = HistoryStore.appending(historySamples, sample)
        if updated != historySamples {
            historySamples = updated
            historyDirty = true
            flushHistory()
        }
        StreakStore.record(account: account.id, usage: usage, now: .now)
    }

    /// Saves history if it changed and a minute has passed since the last save (or `force`).
    private func flushHistory(force: Bool = false) {
        guard historyDirty, force || Date.now.timeIntervalSince(lastHistorySave) >= historySaveInterval else { return }
        historyDirty = false
        lastHistorySave = .now
        HistoryStore.save(historySamples)
    }

    private func exists(_ account: Account) -> Bool { accounts.contains { $0.id == account.id } }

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
        // Compare reset times to the minute: relative resets (Gemini's website) drift by seconds on every check.
        func comparable(_ p: WidgetPayload) -> WidgetPayload {
            func minute(_ l: WidgetLimit?) -> WidgetLimit? {
                guard var l else { return nil }
                l.resetsAt = l.resetsAt.map { Date(timeIntervalSince1970: ($0.timeIntervalSince1970 / 60).rounded() * 60) }
                return l
            }
            var p = p
            p.updated = payload.updated
            p.accounts = p.accounts.map { var a = $0; a.short = minute(a.short); a.long = minute(a.long); return a }
            return p
        }
        if let stored = WidgetShare.read(), comparable(payload) == comparable(stored),
           payload.updated.timeIntervalSince(stored.updated) < 600 { return }
        WidgetShare.write(payload)
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetShare.kind)
    }

    // MARK: Accounts

    func select(_ id: UUID) {
        selectedID = id
        if state(id).signedOut, let account = selected, !readsGeminiApp(account) { signIn(account) }
    }

    /// Gemini accounts read the Gemini Mac app when it's on this Mac (nothing to sign in to here), and the website otherwise.
    func readsGeminiApp(_ account: Account) -> Bool { account.provider == .gemini && GeminiAppQuota.isInstalled }

    func signIn(_ account: Account) {
        if readsGeminiApp(account) { openGeminiApp(account) } else { session(for: account).showSignIn() }
    }

    /// Opens the Gemini Mac app, then checks again once its helper has had a few seconds to start.
    func openGeminiApp(_ account: Account) {
        GeminiAppQuota.open()
        Task {
            try? await Task.sleep(for: .seconds(5))
            refreshSoon(account.id)
        }
    }

    func signOut(_ account: Account) {
        guard exists(account) else { return }
        Task {
            await session(for: account).signOut()
            guard exists(account) else { return }   // removed while signing out: don't bring it back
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

    enum Ring { case outer, inner }

    /// Shows the limit with `key` on one of a Claude account's rings. Picking the limit the other ring shows swaps them.
    func setRingLimit(_ account: Account, ring: Ring, to key: String) {
        guard let index = accounts.firstIndex(where: { $0.id == account.id }) else { return }
        let usage = state(account.id).usage
        var choice = RingChoice(outer: usage?.short?.key ?? accounts[index].rings?.outer,
                                inner: usage?.long?.key ?? accounts[index].rings?.inner)
        switch ring {
        case .outer:
            if choice.inner == key { choice.inner = choice.outer }
            choice.outer = key
        case .inner:
            if choice.outer == key { choice.outer = choice.inner }
            choice.inner = key
        }
        let isDefault = choice == RingChoice(outer: UsageSnapshot.claudeShortKey, inner: UsageSnapshot.claudeLongKey)
        accounts[index].rings = isDefault ? nil : choice
        AccountStorage.save(accounts)
        if let body = bodies[account.id],
           let usage = try? UsageSnapshot.parse(account.provider, body: body, group: accounts[index].geminiGroup, rings: accounts[index].rings) {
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

    /// Services that share one web sign-in (and so one default web storage).
    private static func storeGroup(_ provider: Provider) -> String {
        switch provider {
        case .gemini, .geminiChat: "google"
        default: provider.rawValue
        }
    }

    func addAccount(provider: Provider, name: String) {
        // The first account of a service uses the app's default web storage; extra ones get their own. Gemini and
        // Gemini Chat both sign in with Google, so they count as one service here: otherwise both would share the
        // default store, and signing out of one would sign out the other.
        let hasDefault = accounts.contains { Self.storeGroup($0.provider) == Self.storeGroup(provider) && $0.storeID == nil }
        // Two accounts of one service would both read "Claude"; number the extra ones ("Claude 2") until renamed.
        var nickname = name.trimmingCharacters(in: .whitespaces)
        if nickname.isEmpty {
            let labels = Set(accounts.map(\.label))
            if labels.contains(provider.rawValue) {
                var n = 2
                while labels.contains("\(provider.rawValue) \(n)") { n += 1 }
                nickname = "\(provider.rawValue) \(n)"
            }
        }
        let account = Account(provider: provider, name: nickname, storeID: hasDefault ? UUID() : nil)
        accounts.append(account)
        AccountStorage.save(accounts)
        selectedID = account.id
        if !readsGeminiApp(account) { session(for: account).showSignIn() }
        tick()
    }

    func removeAccount(_ account: Account) { removeAccount(account, wipeSharedStore: false) }

    private func removeAccount(_ account: Account, wipeSharedStore force: Bool) {
        let session = sessions.removeValue(forKey: account.id)
        accounts.removeAll { $0.id == account.id }
        prompted.remove(account.id)
        refetch.remove(account.id)
        menuBarRingKeys.removeAll { $0.hasPrefix(account.id.uuidString + "|") }
        StreakStore.shared.remove(account: account.id)
        states[account.id] = nil
        bodies[account.id] = nil
        AccountStorage.save(accounts)
        if selectedID == account.id { selectedID = accounts.first?.id }
        // Accounts saved before Gemini and Gemini Chat were split can still share the default store; keep it signed in
        // for the one that is left.
        // (A Gemini account read from the Gemini Mac app has no web sign-in, so it doesn't count.)
        let sharesStore = !force && account.storeID == nil && accounts.contains {
            Self.storeGroup($0.provider) == Self.storeGroup(account.provider) && $0.storeID == nil && !readsGeminiApp($0)
        }
        Task { await session?.destroy(wipeSharedStore: !sharesStore) }
        shareWithWidget()
    }

    /// Signs out and removes every account, then erases history, streaks, snoozes and sent-alert records. Display
    /// settings (colors, menu bar style, alert thresholds) are kept.
    func deleteAllData() {
        for account in accounts { removeAccount(account, wipeSharedStore: true) }
        Task { await WebSession.wipeDefaultStore() }
        historySamples = []
        historyDirty = false
        HistoryStore.erase()
        AccountStorage.save([], keepUnknown: false)
        StreakStore.shared.eraseAll()
        CrashReporter.shared.eraseReports()
        notified = []
        menuBarRingColors = [:]
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: "pacer.notified")
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("pacer.streakNudgeSnoozedUntil.") {
            defaults.removeObject(forKey: key)
        }
    }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {}
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}
