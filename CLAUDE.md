# Pacer

A macOS 14+ menu bar app (SwiftUI, `MenuBarExtra`) that shows Claude, ChatGPT and Gemini plan usage as two rings, with pace checks, history, alerts and a widget (`PacerWidget`). Sources are in `Pacer/`, `Shared/` (also used by the widget) and `PacerWidget/`. There's no test target; check UI changes by rendering them (see Docs).

## Versions and releases
- Every change bumps the build (`CURRENT_PROJECT_VERSION`, all four places in `project.pbxproj`) in the same commit, and the commit message ends with `; version <MARKETING_VERSION> (build <N>)`.
- "Notarize it" or "release it" means the full release:
  1. `scripts/release.sh`, which makes a notarized app and `Builds/Pacer-<version> (<build>).dmg`.
  2. `scripts/make_pkg.sh`, which makes a notarized `.pkg` and replaces the older `Pacer-*.pkg` in the Dropbox `Pacer_App-BETA` folder that testers use.

## Docs (rebuild whenever MARKETING_VERSION changes)
Each version (not each build) has its own guide: `docs/FEATURES-<version>.md`, made into `docs/Pacer-<version>-Feature-Guide.pdf`. The README is also made into `docs/Pacer-<version>-README.pdf`. When the version number changes:
1. Copy the previous version's guide to `docs/FEATURES-<new version>.md`. Rewrite "What's new since …" from the git log since the last version change. Check every section against the current code: settings, labels, numbers and what each screen shows.
2. Update `README.md`: the title (`# Pacer <version>`), the highlights and the link to the new guide. Both documents keep the "Created by Brawley Developments" byline under the title.
3. Run `scripts/make_docs.sh`. It renders the app's real views with sample data into `docs/images/`, then makes both PDFs. If `scripts/docs/patch_sources.py` reports a line that no longer matches, update the pattern to fit the new code. If a screen changed, adjust the sample data or captures in `scripts/docs/Shots.swift`.
4. Look at every page of both PDFs: pictures, page breaks, and the version shown in the Settings footer.

Never use `Photos/` in docs. Those images are for hunting bugs, and the pictures must show the current build.
