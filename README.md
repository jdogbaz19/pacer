# Pacer 1.0.1

<p class="byline">Created by Brawley Developments</p>

A menu bar app for macOS that shows how much of your Claude, ChatGPT and Gemini plan limits you've used, and whether you're on pace to run out before they reset.

Pacer draws your usage as two small rings in the menu bar: the outer ring is the short limit (for example Claude's 5-hour session) and the inner ring is the long one (the weekly limit). Click it for the details: percent used, time until each limit resets, a pace check, history, alerts and a desktop widget. You can sign in to several accounts, including two of the same service.

Pacer signs in through the service's own website in a built-in browser window, so it never asks for or stores your password. Everything stays on your Mac. ChatGPT and Gemini support is in beta.

<div class="pair"><img src="docs/images/menubar.png" width="420"></div>
<div class="pair"><img src="docs/images/overview-claude.png" width="200"><img src="docs/images/settings-menubar.png" width="200"></div>

## Highlights

- Two rings for each account, green until 60%, orange until 85%, then red.
- A **pace marker** on each ring and a pace check that tells you when you'd hit a limit at your current rate.
- A **warning pulse** and red menu bar dot when an account reaches 85%.
- **7-day and 30-day history** of your peak usage.
- **Alerts** at the percentages you choose, and when a limit resets, set separately for each service.
- **Ring colors** you choose for each service, also used by the widget.
- **Menu bar text** with your usage percent and reset time, for the 5-hour or 7-day limit.
- **Multiple accounts** with nicknames, and an at-a-glance row of rings.
- **Gemini model groups**, so you pick which group drives the rings.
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

`scripts/release.sh` builds a Developer ID signed, notarized app. `scripts/make_pkg.sh` wraps it in an installer in `Builds/`. The header of each script explains the one-time setup.
