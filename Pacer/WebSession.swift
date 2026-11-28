import AppKit
import WebKit

/// How to sign in to a provider's website and read its plan usage from inside that page.
struct ProviderSpec {
    let host: String
    let loginURL: URL
    let title: String
    let dataNames: [String]
    /// Page-scraped providers load this page on every refresh; API providers fetch from wherever they are.
    let pageURL: URL?
    let script: String
}

extension Provider {
    var spec: ProviderSpec {
        switch self {
        case .claude:
            ProviderSpec(host: "claude.ai", loginURL: URL(string: "https://claude.ai/login")!, title: "Sign in to Claude",
                         dataNames: ["claude", "anthropic"], pageURL: nil, script: """
            const get = async (p) => {
              const r = await fetch(p, {credentials: 'include', headers: {Accept: 'application/json'}});
              const t = await r.text();
              return {status: r.status, cf: r.headers.get('cf-mitigated'), body: t};
            };
            const flag = (x) => x.cf || /Just a moment/.test(x.body);
            const o = await get('/api/organizations');
            if (o.status !== 200) return JSON.stringify({status: o.status, challenge: !!flag(o)});
            let orgs; try { orgs = JSON.parse(o.body); } catch (e) { return JSON.stringify({status: 0}); }
            const org = orgs.find(x => (x.capabilities || []).includes('chat')) || orgs[0];
            if (!org) return JSON.stringify({status: 401});
            const u = await get('/api/organizations/' + org.uuid + '/usage');
            return JSON.stringify({status: u.status, challenge: !!flag(u), body: u.body});
            """)
        case .chatgpt:
            ProviderSpec(host: "chatgpt.com", loginURL: URL(string: "https://chatgpt.com/auth/login")!, title: "Sign in to ChatGPT",
                         dataNames: ["chatgpt", "openai"], pageURL: nil, script: """
            const s = await fetch('/api/auth/session', {credentials: 'include'});
            if (!s.ok) return JSON.stringify({status: s.status});
            let j; try { j = await s.json(); } catch (e) { return JSON.stringify({status: 401}); }
            if (!j.accessToken) return JSON.stringify({status: 401});
            const r = await fetch('/backend-api/wham/usage', {credentials: 'include', headers: {Authorization: 'Bearer ' + j.accessToken}});
            const t = await r.text();
            return JSON.stringify({status: r.status, challenge: !!r.headers.get('cf-mitigated') || /Just a moment/.test(t), body: t});
            """)
        case .gemini, .geminiChat:
            // Gemini Chat always reads this page (the chat limits); Gemini reads it only without the Gemini Mac app
            // (see GeminiAppQuota). The usage lives on a rendered page, not an API, so each refresh loads it and reads its text.
            ProviderSpec(host: "gemini.google.com", loginURL: URL(string: "https://gemini.google.com/usage")!,
                         title: "Sign in to Gemini", dataNames: ["google", "gemini", "gstatic"],
                         pageURL: URL(string: "https://gemini.google.com/usage")!, script: """
            const seen = /\\d+(?:\\.\\d+)?%\\s*(?:used|left|remaining)/i;
            // Signed out, /usage redirects to the chat page with a Sign in button.
            if (!location.pathname.startsWith('/usage') && /Sign in/i.test(document.body.innerText)) return JSON.stringify({status: 401});
            for (let i = 0; i < 40; i++) {
              if (seen.test(document.body.innerText)) break;
              await new Promise(r => setTimeout(r, 250));
            }
            const t = document.body.innerText;
            if (!seen.test(t)) return JSON.stringify({status: /Sign in/i.test(t) ? 401 : 0});
            const lines = t.split('\\n').map(s => s.trim()).filter(Boolean);
            const labelRe = /^(Current usage|Weekly limit|\\d+\\s*-?\\s*h(?:our)?s?\\s+limit)\\b(.*)$/i;
            const pctRe = /(\\d+(?:\\.\\d+)?)%\\s*(used|left|remaining)/i;
            const resetRe = /Resets\\s+(.+)/i;
            const groups = [];
            let cur = null;
            for (let i = 0; i < lines.length; i++) {
              const m = lines[i].match(labelRe);
              if (!m) continue;
              const prev = lines[i - 1];
              // A group's name is the line above its first limit, unless that's the page's "Updated 2 min ago".
              if (prev && !labelRe.test(prev) && !pctRe.test(prev) && !resetRe.test(prev) && prev !== 'Usage' && !/^Updated\\b/i.test(prev)) {
                cur = {name: prev, limits: []};
                groups.push(cur);
              } else if (!cur) {
                cur = {name: 'Usage', limits: []};
                groups.push(cur);
              }
              let percent = null, reset = null;
              const chunk = [m[2], ...lines.slice(i + 1, i + 4)];
              for (const c of chunk) {
                if (labelRe.test(c)) break;
                const p = c.match(pctRe);
                if (p && percent === null) percent = /used/i.test(p[2]) ? parseFloat(p[1]) : 100 - parseFloat(p[1]);
                const r = c.match(resetRe);
                if (r && reset === null) reset = r[1].trim();
              }
              if (percent !== null) cur.limits.push({label: m[1], percent: percent, reset: reset});
            }
            // The page rounds its numbers and gives resets as clock text. Google's own usage call for the same page returns
            // them exactly: [remaining, fractionUsed, kind (1 = 5 hours, 2 = week), [[resetEpochSec, nanos]], ..., limit].
            // Used only for the first group (the chat limits) and only where it agrees with the page to within a point,
            // so a changed reply can't put a wrong number on screen.
            try {
              const w = window.WIZ_global_data || {};
              const first = groups[0];
              if (w.SNlM0e && first) {
                const rpc = await fetch('/_/BardChatUi/data/batchexecute?rpcids=jSf9Qc&source-path=%2Fusage' + (w.cfb2h ? '&bl=' + encodeURIComponent(w.cfb2h) : ''), {
                  method: 'POST', credentials: 'include',
                  headers: {'Content-Type': 'application/x-www-form-urlencoded;charset=UTF-8'},
                  body: 'f.req=' + encodeURIComponent(JSON.stringify([[['jSf9Qc', '[]', null, 'generic']]])) + '&at=' + encodeURIComponent(w.SNlM0e) + '&'
                });
                const line = (await rpc.text()).split('\\n').find(l => l.includes('wrb.fr') && l.includes('jSf9Qc'));
                const exact = {};
                for (const q of JSON.parse(JSON.parse(line)[0][2])[1]) {
                  const used = q[1], epoch = q[3] && q[3][0] && q[3][0][0];
                  if ((q[2] === 1 || q[2] === 2) && typeof used === 'number' && used >= 0 && used <= 1) exact[q[2]] = {used: used * 100, epoch: epoch};
                }
                for (const lim of first.limits) {
                  const e = exact[/weekly/i.test(lim.label) ? 2 : 1];
                  if (!e || Math.abs(e.used - lim.percent) > 1) continue;
                  lim.percent = e.used;
                  const nowSec = Date.now() / 1000;
                  // Seconds, within the next month: anything else (e.g. milliseconds) is ignored and the page's text is used.
                  if (typeof e.epoch === 'number' && e.epoch > nowSec && e.epoch < nowSec + 31 * 86400) lim.resetEpoch = e.epoch;
                }
              }
            } catch (e) {}
            return JSON.stringify({status: 200, body: JSON.stringify({groups: groups.filter(g => g.limits.length)})});
            """)
        }
    }
}

/// Signs in to a provider's website in a web view (cookies live in the app's own web storage, not the
/// Keychain) and reads plan usage with same-origin fetches from inside that page. One per account.
@MainActor
final class WebSession: NSObject, WKNavigationDelegate {
    private let spec: ProviderSpec
    private let storeID: UUID?
    private let webView: WKWebView
    private let window: NSWindow
    private var loadWaiter: CheckedContinuation<Void, Never>?
    private var loadCount = 0

    var isSignInVisible: Bool { window.isVisible }

    /// Called when the sign-in window finishes loading a page the user navigated to (not one we loaded to read usage).
    var onPageLoad: (() -> Void)?

    init(account: Account) {
        spec = account.provider.spec
        storeID = account.storeID
        let config = WKWebViewConfiguration()
        config.websiteDataStore = account.storeID.map { WKWebsiteDataStore(forIdentifier: $0) } ?? .default()
        webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 480, height: 720), configuration: config)
        // Some sign-in pages refuse embedded browsers that don't look like Safari.
        webView.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Safari/605.1.15"
        window = NSWindow(contentRect: webView.frame, styleMask: [.titled, .closable, .resizable],
                          backing: .buffered, defer: false)
        window.title = Self.windowTitle(spec, account)
        window.contentView = webView
        window.isReleasedWhenClosed = false
        window.center()
        super.init()
        webView.navigationDelegate = self
    }

    private static func windowTitle(_ spec: ProviderSpec, _ account: Account) -> String {
        let nickname = account.name.trimmingCharacters(in: .whitespaces)
        return nickname.isEmpty ? spec.title : "\(spec.title) (\(nickname))"
    }

    func updateTitle(for account: Account) { window.title = Self.windowTitle(spec, account) }

    func showSignIn() {
        CrashReporter.note("Open sign-in window for \(spec.host)")
        if webView.url?.host != spec.host { webView.load(URLRequest(url: spec.loginURL)) }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func hideSignIn() { window.orderOut(nil) }

    func signOut() async {
        let store = webView.configuration.websiteDataStore
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        let records = await store.dataRecords(ofTypes: types)
        await store.removeData(ofTypes: types, for: records.filter { record in
            storeID != nil || spec.dataNames.contains { record.displayName.contains($0) }
        })
        webView.load(URLRequest(url: spec.loginURL))
    }

    /// Clears everything in the app's default web storage (used by Delete my data, after every account is removed),
    /// including sign-ins of accounts whose window was never opened this launch.
    static func wipeDefaultStore() async {
        let store = WKWebsiteDataStore.default()
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        let records = await store.dataRecords(ofTypes: types)
        await store.removeData(ofTypes: types, for: records)
    }

    /// Wipes this account's storage for good (used when the account is removed).
    /// `wipeSharedStore` is false when another account still uses the same default web storage (accounts saved
    /// before Gemini and Gemini Chat were told apart): its cookies stay, so that account keeps its sign-in.
    func destroy(wipeSharedStore: Bool = true) async {
        window.orderOut(nil)
        if storeID != nil || wipeSharedStore { await signOut() }
        if let storeID { try? await WKWebsiteDataStore.remove(forIdentifier: storeID) }
    }

    /// Returns the raw usage JSON body for the provider to parse.
    func fetchUsageBody() async throws -> String {
        if let pageURL = spec.pageURL {
            // Page-scraped provider: load the page fresh each time. A redirect to another host means signed out.
            if window.isVisible && webView.url?.host != spec.host { throw UsageError.signedOut }
            await load(pageURL)
            guard webView.url?.host == spec.host else { throw UsageError.signedOut }
        } else {
            if webView.url?.host != spec.host {
                // Mid sign-in (e.g. bounced to a Google or Apple page): don't navigate away from it.
                if window.isVisible { throw UsageError.signedOut }
                await load(spec.loginURL)
            }
            guard webView.url?.host == spec.host else { throw UsageError.network }
        }

        let raw: Any?
        do { raw = try await runScript() }
        catch { throw UsageError.network }

        struct Envelope: Decodable { let status: Int; let challenge: Bool?; let body: String? }
        guard let text = raw as? String, let envelope = try? JSONDecoder().decode(Envelope.self, from: Data(text.utf8))
        else { throw UsageError.unexpected }

        if envelope.challenge == true { throw UsageError.challenge }
        switch envelope.status {
        case 200:
            guard let body = envelope.body else { throw UsageError.unexpected }
            return body
        case 401, 403: throw UsageError.signedOut
        case 429: throw UsageError.rateLimited
        case 0: throw UsageError.unexpected
        case let code: throw UsageError.http(code)
        }
    }

    /// Runs the usage script, giving up after 30 seconds so a stalled page can't leave this account unchecked for good.
    /// (A late result is ignored.)
    private func runScript() async throws -> Any? {
        @MainActor final class Once { var done = false }
        let once = Once()
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Any?, Error>) in
            Task { @MainActor [webView, script = spec.script] in
                do {
                    let result = try await webView.callAsyncJavaScript(script, contentWorld: .page)
                    if !once.done { once.done = true; continuation.resume(returning: result) }
                } catch {
                    if !once.done { once.done = true; continuation.resume(throwing: error) }
                }
            }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(30))
                if !once.done { once.done = true; continuation.resume(throwing: UsageError.network) }
            }
        }
    }

    private func load(_ url: URL) async {
        loadCount += 1
        let count = loadCount
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            loadWaiter = continuation
            webView.load(URLRequest(url: url))
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(20))
                // Only give up on this load, never on a later one that is still going.
                if self?.loadCount == count { self?.finishLoad() }
            }
        }
    }

    private func finishLoad() {
        loadWaiter?.resume()
        loadWaiter = nil
    }

    nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor in
            let ours = self.loadWaiter != nil
            self.finishLoad()
            if !ours, self.window.isVisible { self.onPageLoad?() }
        }
    }

    nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        Task { @MainActor in self.finishLoad() }
    }

    nonisolated func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        Task { @MainActor in self.finishLoad() }
    }
}
