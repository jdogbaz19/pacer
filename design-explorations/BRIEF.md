# Pacer UI redesign brief

Pacer is a macOS menu bar app. Clicking the menu bar item opens a ~320pt wide panel showing how much of the user's
Claude, ChatGPT and Gemini plan limits are used, and whether they are on pace to run out before the limit resets.
Every account has a short limit (5-hour session, the outer ring) and a long one (weekly, the inner ring).
Color: green under 60%, orange 60-85%, red above 85%. The user is unhappy with the current UI.

## What the current UI looks like (build 15)
Look at these real renders of the current panel before you design anything:
- `../docs/images/overview-claude.png`    (main screen)
- `../docs/images/overview-gemini.png`    (tallest screen, ~850pt)
- `../docs/images/insights-plan.png`, `../docs/images/history-7d.png`
- `../docs/images/settings-menubar.png`, `../docs/images/settings-accounts.png`
- `../docs/images/menubar-multi.png` (the menu bar item itself)

## What is wrong with it (fix these, don't repeat them)
1. **Three layers of navigation before any data.** Account chips, then Overview/History/Insights/Settings tabs, then
   a row of account rings (a duplicate of the chips), then inside Settings another 5-icon tab row, and inside
   Insights another Plan/Streaks switch. About 200pt of chrome before the first number.
2. **No hierarchy.** Everything is the same weight: ring, three percent rows, an orange warning box, a gray pace line,
   a second gray pace line, a big "Use Gemini now" card, a beta notice, an "Updated" footer. The user has to read it
   all to answer one question: "am I OK, and if not, when do I run out and what should I use instead?"
3. **The big ring doesn't show the percent.** It shows a countdown, and the percent is in a list below. The ring needs a
   legend line ("the tick marks an even pace") to be understood. Tapping a ring to change what the center shows is hidden.
4. **Panel height jumps** between 530pt and 850pt when switching tabs or accounts (Gemini overview, Menu bar settings),
   so the panel resizes under the cursor and can run off a small screen.
5. **Settings is a long form inside a popover**: 5 menu bar styles, 4 toggles, a 5-row ring checklist with color bars,
   launch at login, a wrapping footer. The Accounts tab shows an unlabeled text field next to "Sign out" and "Remove".
6. **Duplicate controls**: Gemini has a "Rings show" picker AND a clickable group list that does the same thing.
7. **Blue is overloaded**: selected chip, average line, Refresh link, selected tile, tab icon. A red dot on a chip has no
   explanation.
8. Dim, low-contrast gray text (`opacity 0.74`) is used for most supporting text.

## Sample data to use (same in every design, so they can be compared)
Now is 11:37 PM.
- **Claude Work**: 5-hour session 72%, resets in 2h 9m. Weekly (all models) 38%, resets in 3d 6h. Weekly Sonnet 21%.
  Pace: on track to hit the 5-hour limit in 1h 7m, which is 1h 3m before reset. Weekly is on pace.
- **ChatGPT**: 5-hour 88%, resets in 1h 40m. Weekly 64%, resets in 2d 4h. Near limit (red dot).
- **Gemini**: group "Gemini Models": 5-hour 18% (3h 20m), weekly 31% (4d 2h). Other groups: "Claude and GPT models"
  5-hour 6% / weekly 12%; "Gemini 4 Argon" 5-hour 44% (2h 5m) / weekly 27% (4d 2h). Gemini is in beta.
- Recommendation: "Use Gemini now - 46% of its 5-hour limit will still be free at reset."
- History (Claude, last 7 days, peak %): Tue 69, Wed 88, Thu 54, Fri 35, Sat 100, Sun 63, Mon 72.
- Plan, next 24h, per account: in use / locked out / fresh. Best window: start a long ChatGPT task at 1:17 AM.
- Features that must remain reachable: switch accounts, add account, 7d/30d history, 24h plan, weekly streaks,
  5 menu bar styles (Rings, Pace bar, Sparkline, Pace delta, Ticker), ring colors per service, alerts per service
  (thresholds and on-reset), show usage % / reset time, 5h vs 7d text, pulse near limit, up to 5 rings in the menu bar,
  launch at login, sign out / remove / rename account, Refresh, Quit.

## Deliverable
ONE self-contained HTML file (inline CSS, tiny inline JS allowed, no external requests, no frameworks) saved to
`design-explorations/<your-name>.html` next to this brief. It is a static design mockup, not working code.
The page shows, side by side on a neutral backdrop, at least THREE panel frames, each exactly 320px wide with rounded
corners like a macOS menu bar popover:
  1. the main screen (this is the one that matters most),
  2. one more screen of your choice that shows how History / Plan / Streaks are handled in your idea,
  3. Settings, showing how you stopped it being a long form.
Also draw the menu bar item (a 24px-high strip) above the frames, for your idea of what the menu bar shows.
Support both dark and light via `prefers-color-scheme`, with dark as the default look. Real text sizes only (13px body
minimum, nothing under 11px). Contrast must be readable, no 74% gray text on dark gray.
Add a 3-line caption under each frame: what it is, and what problem from the list above it solves.
Then reply with 5 lines max: the idea, what you removed, what you merged, the main risk.

Do not modify any Swift files or any other file in the project.
