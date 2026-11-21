# Pacer: Feature Guide

Pacer is a menu bar app for macOS 14+ that tracks your AI plan usage in one place. It reads the same usage numbers each service shows on its own website, and adds a pace check, history, alerts and a widget on top.

## 1. Services

| Service | Outer ring (short limit) | Inner ring (long limit) | Extra limits |
|---|---|---|---|
| **Claude** | 5-hour session | Weekly (all models) | Weekly Opus, Weekly Sonnet (when your plan has them) |
| **ChatGPT** | Shortest limit window (for example the 5-hour limit) | Longer window (for example weekly) | Titles come from the window length: 5-hour, Weekly, Monthly, or "N-hour / N-day limit" |
| **Gemini** | 5-hour limit ("Current usage" on the page) | Weekly limit | none |

ChatGPT and Gemini support is still in beta testing. Pacer marks them "Beta" on the welcome screen and in the add-account menu, and their Overview page says so.

If a service only reports one limit, Pacer shows just one ring, placed by its length (a window of two days or less is the short ring, otherwise the long one).

## 2. Sign-in and privacy

- Choose **Sign in** and Pacer opens the service's own login page in a window. You sign in there like in any browser, including two-factor prompts.
- Pacer never sees or stores your password. It keeps only the browser session (cookies) that the sign-in creates, in the app's own web storage.
- Usage is read by a hidden web view that is already signed in: for Claude and ChatGPT it calls the same usage endpoints the websites use, and for Gemini it loads the usage page and reads the numbers from it.
- If a service shows a verification check ("Just a moment…"), Pacer says so and asks you to choose Sign In to complete it.
- No Pacer server exists: nothing is sent anywhere except to the service you signed in to.

## 3. Menu bar

- **Two rings** show both limits at a glance, coloured green below 60%, orange below 85% and red above.
- **Reset countdown** (optional): shows the time until the short limit resets next to the rings.
- **Busiest account** (optional): with several accounts, the menu bar shows whichever is highest instead of the selected one.
- The app has no Dock icon; it lives only in the menu bar.

## 4. The panel

Click the rings to open the panel.

- A first-run welcome offers Claude, ChatGPT or Gemini to sign in to; you can add more later.
- For each limit: the percentage used, a progress bar and "resets in …" time.
- **Pace check**: compares how much you've used with an even pace across the limit's window.
  - "On pace. An even pace would be X% by now."
  - "Ahead of pace": if you keep using it at the current rate, Pacer tells you roughly when you'll hit the limit and how many minutes before the reset that is.
  - Pacer stays quiet early in a window (the first 10 minutes) and below 5% used, because projections would be noise.
- A last-updated time and a **Refresh** button.
- A clear signed-out state with a **Sign In…** button.
- Switching accounts uses the chips at the top. The **+** button in the top right adds an account.
- **Pace marker**: a small tick on each ring shows where an even pace would be right now. If the colored arc is past the tick, you're ahead of pace.
- **All accounts at a glance**: with more than one account, a row of small rings at the top of Overview shows every account. Click one to switch.
- **Warning pulse**: a ring at 85% or more glows slowly, its account chip gets a red dot, and the menu bar icon gets a red dot. Turn it off in Settings > Menu bar. It does not animate when macOS Reduce Motion is on.
- The tab highlight in the panel and in Settings slides to the tab you pick.

## 5. History

The **History** page charts the peak usage per day for the selected account (the short limit when there is one, otherwise the long limit), and summarizes how many days you hit your limit and which day was busiest. Switch between **7d** and **30d**. A dashed line marks the average peak. Click a bar to see that day's peak. Pacer keeps 30 days of samples in `~/Library/Application Support/Pacer/history.json`. History builds from first launch, so a new install has to run for a day before there's anything to chart.

## 6. Alerts

Pacer sends macOS notifications. Settings:

- **Warn me at** one or more percentages (default 80% and 95%). Each fires once per limit window, for the highest threshold crossed, so you don't get repeats.
- **Tell me when my limit resets**: a "fresh again" notification when a heavily used limit (50% or more) drops back down.
- **Only alert for the short limit.**

## 7. Multiple accounts

Add as many accounts as you like, from any service, with an optional name ("Work", "Personal"). Extra accounts get their own isolated web storage, so two accounts of the same service can be signed in at once. Each account can be signed in again, signed out or removed from Settings. Every account refreshes on its own.

## 8. Desktop widget

The Pacer widget shows each account's two limits with their percentages and reset times on your desktop or in Notification Center. The app shares its latest readings with the widget through an App Group file, and the widget refreshes about every 15 minutes. When an account is signed out, the widget says so.

## 9. Refreshing

- Usage refreshes automatically every 5 minutes, and immediately after you sign in.
- **Refresh** in the panel fetches on demand.
- If a service rate-limits Pacer, it backs off for 30 minutes before trying that account again.
- Errors are shown plainly in the panel: signed out, a verification check, rate limited, server error, can't reach the service, or an unexpected response.

## 10. Settings

Settings has four icon tabs:

- **Rings**: outer and inner ring colors.
- **Alerts**: alert options (section 6).
- **Menu bar**: reset time next to the rings, the busiest account, pulse rings near the limit, launch at login.
- **Accounts**: account list with sign in, sign out, remove, and **Add account…**

The version number and **Quit Pacer** sit at the bottom of every tab.

## 11. Distribution

`scripts/release.sh` archives the app, exports it with the Developer ID certificate, notarizes it and produces `Builds/Pacer-<version>.dmg` for download outside the App Store. The app is sandboxed and uses hardened runtime.

## 12. Limitations

- macOS only. The Windows port lives in `Code/Windows`, and `Gemini Build` is a separate Swift package, not part of the main app.
- Pacer reads the websites' usage data, which the services can change without notice. A change may cause "Unexpected response" until Pacer is updated.
- History starts at first launch and keeps 30 days.
- Gemini's reset time is read from text like "at 11:50 PM", so it is shown in your local time and assumes the next occurrence.
