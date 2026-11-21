# Pacer 1.0.1 (build 15): Update Guide

<p class="byline">Created by Brawley Developments</p>

This guide lists what changed in Pacer since the last guide, which covered **1.0.1 (build 6)**. It describes builds 7 to 15. Everything is in the app you get from the build 15 installer.

*Pictures are rendered from build 15's own screens, filled with sample numbers.*

## At a glance

- **New Insights tab** with a 24-hour **Plan** and weekly **Streaks**.
- **"Which account to use"** card on Overview.
- **Five menu bar styles**, and up to **five ring pairs** at once.
- **Gemini numbers now come from the Gemini Mac app**, with no sign-in.
- **Click a ring** to choose which limit the reset time follows.
- **Easier to read, and smoother**: clearer text, tab changes crossfade, and the panel opens by itself on a first install.
- **New About tab** in Settings: what Pacer saves and sends, a support email, and **Delete my data**.
- **Better VoiceOver support** for the logo, the add-account button, color pickers and checkboxes.
- **Fixed**: the Plan timeline stopped short of its right edge.

## New: Insights

<div class="pair"><img src="images/insights-plan.png" width="250"><img src="images/insights-streaks.png" width="250"></div>

A fourth tab, **Insights**, sits between History and Settings. It has two screens.

### Plan

Plan looks at every signed-in account over the next 24 hours.

- A **timeline** with a lane for each account: *In use*, *Locked out* (at its limit, or on pace to reach it before the reset) and *Fresh* (after the limit resets).
- **Best time for a big task**: the account with the most room left now, and when to start a long task: right after the soonest busy account resets. That time is outlined on the timeline as the *Best window*.
- **Heads up**: each account that is locked out, or on pace to run out, with the times.

### Streaks

Streaks follows the **selected account's weekly limit**. Weeks run Monday to Sunday.

- **Week streak**: how many finished weeks in a row stayed under the limit. Under 85% is *Clean*, 85% to 99% is a *Close call* and still counts, and 99% or more ends the streak.
- **Last 10 weeks** as a strip of colored blocks, plus this week with a dashed outline.
- **This week's goals**: stay under the weekly limit, never hit the 5-hour limit, and use at least 50% of the week.
- **Use it or lose it**: when a weekly limit is on course to leave 30% or more unused, a card says so, with **Snooze until tomorrow**.

Streaks are kept on your Mac, and unlike History's 30 days they are kept for good. Your existing History fills in the first weeks.

## New: which account to use

<div class="fig"><img src="images/overview-claude.png" width="250"></div>

With two or more accounts that have usage, Overview shows a card at the bottom, for example **"Use Gemini now"**. It ranks your accounts by how much of their limit should still be free when it resets, at your current pace, and gives each account a bar. **Open** takes you to the top account (its website, or the Gemini app). If every account is going to run out, the card says **Everything is tight** and which one is back first.

## New: menu bar styles and several rings

<div class="fig"><img src="images/menubar-styles.png" width="295"></div>

Settings → Menu bar now starts with a tile for each style:

- **Rings** (the original): 5-hour outside, weekly inside.
- **Pace bar**: a bar with a tick where an even pace would be.
- **Sparkline**: the last 12 hours as a tiny line.
- **Pace delta**: how far ahead of or under pace you are, and when you'd run out.
- **Ticker**: every account's percent at a glance.

Pace bar and Sparkline can still show your usage % and reset time as text.

<div class="fig"><img src="images/menubar-multi.png" width="320"></div>

Under **Rings in the menu bar**, tick any mix of accounts and Gemini model groups to show up to **five ring pairs** side by side. Each pair gets a small color bar under it, and you choose the colors. At least one pair always stays on. This list appears once you have more than one account or group.

## Changed: Gemini

- When the **Gemini Mac app** is on your Mac, Pacer reads usage from it. You get the same groups its Usage panel shows (*Gemini Models*, *Claude and GPT models*, *Gemini 4 Argon*), with no sign-in. Without the app, Pacer signs in to gemini.google.com as before, which only shows the chat limits.
- If the Gemini app isn't running, Gemini shows **"Can't reach the Gemini app"** with an **Open Gemini** button, and Pacer checks again every 15 seconds.
- Gemini checks run **every 15 seconds** while usage moves when read from the app. The website is still once a minute.
- A Gemini account read from the app has no Sign in or Sign out in Settings → Accounts, only **Remove**.
- **Permission change:** Pacer now has read-only access to one folder, `~/.gemini/antigravity/log/`, to find the port the Gemini app's helper uses on your Mac. It reads nothing else there and sends nothing off your Mac.

## Changed: Overview

<div class="fig"><img src="images/overview-gemini.png" width="250"></div>

- **Click a ring**: click the outer ring for the 5-hour limit or the inner ring for the weekly one. The label in the middle reads *5-hour reset* or *weekly reset*, and the menu bar text follows your choice.
- **Click a Gemini model group** to show its rings. A check mark shows the current one (the **Rings show** menu still works).
- **Pace check** wording: "…before the reset" now shows hours and minutes ("1h 3m"), not just minutes.
- **Reset times** always show hours and minutes ("0h 45m"), never minutes alone.
- The whole account tile in the row at the top, and the whole group, respond to a click, not just the ring and the name.

## New: About, and deleting your data

<div class="fig"><img src="images/settings-about.png" width="250"></div>

Settings has a fifth icon tab, **About**. It explains in plain words:

- **Privacy**: Pacer has no server and no analytics, and sends nothing to the developer. You sign in on the service's own page, and Pacer only asks that service for your usage numbers.
- **Saved on this Mac**: your accounts and nicknames, 30 days of usage history, each week's peak for Streaks, and a small file the widget reads.
- **Contact**: the support email address.
- **Delete my data**: signs out and removes every account, and erases history, streaks and widget data. It asks you to confirm first and can't be undone. Your display settings (colors, menu bar style, alert percentages) stay.

## Changed: look and feel

- **Clearer text**: supporting text on the panel is darker on light backgrounds and lighter on dark ones, so it's easier to read.
- **VoiceOver**: the Pacer logo, the add-account button, the ring color pickers and the checkboxes now have proper spoken labels.
- **Smoother tab changes**: switching tabs crossfades instead of jumping, and the panel changes size at most once.
- **First install**: Pacer opens its panel by itself the first time it runs on a Mac with no accounts, so you go straight to sign-in. An update on a Mac that already has accounts never does this.

## Fixed

- **Plan timeline**: each lane stopped short of the right edge, leaving a gray gap in the last hours that should show as *Fresh*. Lanes now fill the whole 24 hours.

## Updating

Open **Pacer-1.0.1 (15).pkg** and follow the installer. It replaces the version you have, and your accounts, colors, alerts and history carry over.
