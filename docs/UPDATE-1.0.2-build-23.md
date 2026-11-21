# Pacer 1.0.2 (build 23): Update Guide

<p class="byline">Created by Brawley Developments</p>

This guide lists what changed in Pacer since the last guide, which covered **1.0.2 (build 22)**. Everything is in the app you get from the build 23 installer, or from **Check for update** in Settings.

*Pictures are rendered from build 23's own screens, filled with sample numbers.*

## At a glance

- **New: the 5-hour reset time** on each account card, for example "5-hour window resets at 11:40 PM".
- **Changed: forecasts** now follow how fast you've used quota recently, and say which limit and how much is left.
- **Changed: new support email**, brawleydevelopments@gmail.com, for questions and problem reports.
- **Fixed:** about 30 smaller problems, from repeated alerts to updates that never checked. See **Fixed** below.

## New: when the 5-hour window resets

<div class="fig"><img src="images/home-claude.png" width="250"></div>

Under the bars, each account card now says the clock time its 5-hour window starts over: for example **5-hour window resets at 11:40 PM**, or **tomorrow at 1:10 AM** when it's after midnight. It follows your Mac's 12- or 24-hour clock. The countdown next to the percent is still there.

## Changed: forecasts and the headline

- **Clearer headline.** Instead of "Claude runs out in 10m", which read like 10 minutes left, it now says which limit and how much is left, for example **Claude's 5-hour limit: 4% left. At this pace it runs out in about 10m.** The next line gives the clock time it resets, so you never see two durations side by side.
- **Recent pace.** Forecasts now use how fast you've used quota in the last 45 minutes or so (the last few hours for weekly limits), not the average since the window started. If you take a break, the "runs out" warning goes away instead of lingering for an hour.
- **Fewer false alarms on weekly limits.** A weekly forecast now waits until 6 hours into the week, so a burst on Monday morning no longer says you'll run out in 3 hours.
- **Problems in the headline.** If Pacer can't get usage for an account, the headline says so (for example "Can't reach the Gemini app" or "Claude is signed out") with an orange dot. Before, it showed a green "Checking your usage…".
- **Which account to use** now looks at both the 5-hour and the weekly limit, so an account that's used up for the week is never recommended. The Plan's "Work in … now" skips accounts that are about to lock out.
- **After a reset**, numbers no longer show "back in now": a limit whose reset time has passed counts as fresh, and Pacer checks again about 20 seconds after each reset.
- **Times** under an hour read "28m", not "0h 28m".

## Fixed

**Alerts and accounts**

- Gemini Chat could send the same alert on every check. Each alert now goes out once per limit window.
- Gemini and Gemini Chat shared one Google sign-in, so signing out of one signed out the other. A new Gemini Chat account now gets its own sign-in.
- Removing an account, or **Delete my data**, while a check was running could bring back that account's history and streaks.
- When a sign-in expired days later, the sign-in window no longer opened by itself. It does again.
- A second account of the same service is now named "Claude 2" (and so on) until you give it a nickname.

**History, streaks and dates**

- History was saved on every check, rewriting a large file every 15 seconds. It's now saved at most once a minute, off the main thread.
- A clock that jumped forward could wipe history. It's now kept relative to the real time.
- Changing your Mac's time zone could reset your streak. Streaks are now stored by date and existing ones are moved over.
- If you hit the weekly limit this week, Streaks now says so instead of still showing the old streak.
- Gemini Chat reset dates near New Year could land a year off.

**Menu bar, widget and screens**

- The Ticker style now shows at most 3 accounts and then "+N", follows the 5-hour/7-day choice, and gives two accounts with the same short name a number.
- Pace delta no longer shows "out in resetting" at the limit; it says "at limit". Colors match the rounded percent shown.
- Settings → Style and text hides the text options that Pace delta and Ticker don't use.
- In Rings in the menu bar, the other boxes are greyed out once 5 rings are on.
- A long nickname no longer runs under "‹ Overview" on the details screen.
- The widget dims its numbers and says "Updated 2h ago" when Pacer hasn't updated it for over an hour. An account with no usage yet says "Waiting for usage" instead of "Open Pacer to start".

**Updates and problem reports**

- Automatic update checks only started after you opened Settings once. They now start when Pacer launches.
- A problem report could be moved before Mail had attached it. Pacer now attaches a copy.
- macOS crash and hang reports no longer pop up an alert in the middle of using Pacer, and a crash Pacer already caught isn't reported twice.
- Pacer keeps at most 10 problem reports in total, newest first.

## Changed: support email

Questions and problem reports now go to **brawleydevelopments@gmail.com**. Settings → **About and privacy** shows the new address, and the **Send Report…** email is addressed to it.

## Privacy and permissions

- **No new permissions.** Pacer reads the same folders and connects to the same places as build 22.
- **Delete my data** now also clears all of Pacer's web storage, so no sign-in is left behind, even for an account whose window you never opened.

## Updating

Open Pacer's **Settings → Check for update** and choose Install Update. Otherwise open **Pacer-1.0.2 (23).pkg** and follow the installer. Your accounts, colors, alerts, history and streaks carry over. Streaks saved by earlier builds are moved to the new format the first time build 23 opens.
