# Pacer 1.0.2

<p class="byline">Created by Brawley Developments</p>

A menu bar app for macOS that shows how much of your Claude, ChatGPT and Gemini plan limits you've used, and whether you're on pace to run out before they reset.

Pacer draws your usage as two small rings in the menu bar: the outer ring is the short limit (for example Claude's 5-hour session) and the inner ring is the long one (the weekly limit). Click it for the details: percent used, time until each limit resets, a pace check, history, a plan for the next 24 hours, weekly streaks, alerts and a desktop widget. You can sign in to several accounts, including two of the same service.

Pacer signs in through the service's own website in a built-in browser window, so it never asks for or stores your password. Gemini usage comes straight from the Gemini Mac app when it's installed. Everything stays on your Mac.

<div class="pair"><img src="docs/images/menubar.png" width="420"></div>
<div class="pair"><img src="docs/images/overview-claude.png" width="200"><img src="docs/images/settings-menubar.png" width="200"></div>

## Highlights

- Two rings for each account, green until 60%, orange until 85%, then red.
- A **pace marker** on each ring and a pace check that tells you when you'd hit a limit at your current rate.
- A **warning pulse** and red menu bar dot when an account reaches 85%.
- **7-day and 30-day history** of your peak usage.
- **Plan**: a 24-hour timeline of all your accounts, the best time for a big task and lockout warnings.
- **Streaks**: weeks without hitting the weekly limit, with goals for this week.
- A **card that says which account to use now**, based on how much of each limit will still be free at reset (an estimate from your current pace).
- **Alerts** at the percentages you choose, and when a limit resets, set separately for each service.
- **Ring colors** you choose for each service, also used by the widget.
- **Menu bar text** with your usage percent and reset time, for the 5-hour or 7-day limit.
- **Five menu bar styles**: Rings, Pace bar, Sparkline, Pace delta and Ticker.
- **Up to five ring pairs** in the menu bar, each with its own color bar.
- **Multiple accounts** with nicknames, and an at-a-glance row of rings.
- **Gemini model groups** from the Gemini Mac app, so you pick which group drives the rings.
- A **desktop widget**.
- Refreshes every 15 seconds while your usage is moving, and backs off when it's quiet.

For the full feature guide, see [docs/FEATURES-1.0.1.md](docs/FEATURES-1.0.1.md) (also available as a PDF in `docs/`).

## Requirements

macOS 14 or later.

## Build and release

```bash
xcodebuild -scheme Pacer -destination 'platform=macOS' -derivedDataPath build build
```

```bash
scripts/release.sh
scripts/make_pkg.sh
```

`scripts/release.sh` builds a Developer ID signed, notarized app. `scripts/make_pkg.sh` wraps it in an installer. Both go in `Pacer/Builds/<version>/`, two folders up from here, and the installer is also copied to the shared Dropbox folder. The header of each script explains the one-time setup.
