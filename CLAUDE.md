# Pacer

A macOS 14+ menu bar app (SwiftUI, `MenuBarExtra`) that shows Claude, ChatGPT and Gemini plan usage as two rings, with pace checks, history, alerts and a widget (`PacerWidget`). Sources are in `Pacer/`, `Shared/` (also used by the widget) and `PacerWidget/`. There's no test target; check UI changes by rendering them (see Docs).

## Versions and releases
- Every change bumps the build (`CURRENT_PROJECT_VERSION`, all four places in `project.pbxproj`) in the same commit, and the commit message ends with `; version <MARKETING_VERSION> (build <N>)`.
- "Notarize it" or "release it" means the full release:
  1. `scripts/release.sh`, which makes a notarized app and `../../Builds/<version>/Pacer-<version> (<build>).dmg` (the top-level Pacer/Builds folder).
  2. `scripts/make_appcast.sh` (`PUBLISH=yes` uploads to the GitHub release on jdogbaz19/pacer-releases) zips the app, signs it for Sparkle and rebuilds `../../Builds/updates/appcast.xml`; installed copies read `releases/latest/download/appcast.xml`. The private key is in the login Keychain and must never be committed.
  3. `scripts/make_pkg.sh`, which makes a notarized `.pkg` and replaces the older `Pacer-*.pkg` in the Dropbox `Pacer_App-BETA` folder that testers use.

## Crash reports
`Pacer/CrashReporter.swift` saves a report when Pacer crashes or stops without quitting, and asks the tester on the next launch to email it to brawleydevelopments@gmail.com. `scripts/release.sh` keeps each build's dSYMs in `../../Builds/<version>/dSYMs/<build>/`; to review a report, run `scripts/symbolicate.sh <report.txt>`, which names the Pacer function and line for each frame. Reports go in `../../Docmuments /Tests:bugs/`. Breadcrumbs (`CrashReporter.note`) must never include account names, usage numbers, page text or sign-in details.

## Docs: only two documents
Pacer has exactly two documents, both PDFs with the app icon at the top and the "Created by Brawley Developments" byline under the title. Don't make any other guides or READMEs unless asked.
1. **Update guide** (`docs/UPDATE-<version>-build-<build>.md` → `Pacer-Update-<version>-build-<build>.pdf`): what changed since the previous update guide. Find the previous one in `docs/` (the newest `UPDATE-*.md`; the first one covered everything since build 6, the last feature guide) and describe only what is new since then, in plain words: new, changed and fixed, plus any permission or privacy change. Start the file as a copy of the previous guide's layout, and name the previous guide's build in the intro.
2. **User manual** (`docs/USER-MANUAL.md` → `Pacer-User-Manual-<version>.pdf`): what the app does and how to use it, written to be sent to people as a sales pitch: the problem, why Pacer, getting started, how to use each screen, privacy and questions. Keep it accurate to the current build.

**The PDFs go in `Pacer/Docmuments /Manuals and update guids /`** (two levels up from this folder; the odd spelling and trailing spaces are the real names), not in `docs/`. `make_docs.sh` writes them there. The Markdown sources and `docs/images/` stay in `docs/`.

Make them only when Josh asks (not automatically after a release or version change). Steps:
1. Check the code for what changed since the last update guide (`git diff`, or compare `build/docs/src` from the last run) and rewrite both Markdown files. Check every claim against the code: settings, labels, numbers and what each screen shows.
2. Run `scripts/make_docs.sh`. It renders the app's real views with sample data into `docs/images/`, then makes both PDFs. If `scripts/docs/patch_sources.py` reports a line that no longer matches, update the pattern to fit the new code. If a screen changed, or there's a new screen, adjust the sample data or captures in `scripts/docs/Shots.swift`.
3. Look at every page of both PDFs: pictures, page breaks, and the version and build shown in the Settings footer.

The older `FEATURES-*.md`, README PDFs and feature guides are no longer made. `README.md` stays as the repo's readme.

Never use the screenshots in `Docmuments /Tests:bugs/` (two levels up from this folder, at `Pacer/Docmuments /Tests:bugs/`) in docs. Those images are for hunting bugs, and the pictures must show the current build.
