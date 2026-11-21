# Pacer 1.0.1 (build 14): Feature Guide

<p class="byline">Created by Brawley Developments</p>

Pacer is a menu bar app for macOS 14 or later that keeps an eye on your AI plan limits for **Claude**, **ChatGPT** and **Gemini**. It reads the same usage numbers each service shows you (Gemini's come from the Gemini Mac app), and adds a pace check, history, a plan for the next 24 hours, weekly streaks, alerts, ring colors and a desktop widget.

*Every picture in this guide is rendered from the screens of Pacer 1.0.1 (build 14), filled with sample numbers.*

## What's new since build 6

- **Insights tab**: a **Plan** for the next 24 hours across all your accounts, and weekly **Streaks** with goals.
- **Which account to use**: a card on Overview ranks your accounts by how much of their limit will still be free at reset. This is an estimate from your current pace, not a guarantee.
- **Five menu bar styles**: Rings, Pace bar, Sparkline, Pace delta and Ticker.
- **Several rings in the menu bar**: show up to five accounts or Gemini model groups, each with its own color bar.
- **Gemini usage from the Gemini Mac app**: the same groups and numbers as its Usage panel, with no sign-in.
- **Click a ring** on Overview to choose which limit the reset time follows. Click a Gemini model group to show its rings.
- **The panel opens by itself** the first time Pacer runs, so a new install goes straight to sign-in.
- **Easier to read**: darker supporting text, and tab changes now crossfade smoothly.
- **Reset times always show hours and minutes**, for example "0h 45m".

## What's new since 1.0.0

- **Pace marker** on each ring, so you can see at a glance whether you're ahead of an even pace.
- **Warning pulse**: rings glow, and a red dot appears on the account and in the menu bar, when an account reaches 85%.
- **All accounts at a glance**: a row of small rings at the top of Overview.
- **30-day history** with a 7d / 30d switch, an average line and click-a-bar detail.
- **Ring colors** and **alerts** set separately for each service.
- **Gemini model groups**: pick which group the rings follow.
- **Menu bar text**: your usage % and time until reset, for the 5-hour or the 7-day limit.
- **Faster refreshing**: every 15 seconds while your usage is moving.
- **Account nicknames**, shown on the chips, in alerts and in the widget.
- **New Settings** with five icon tabs: Rings, Alerts, Menu bar, Accounts and About.
- **ChatGPT and Gemini are marked Beta.**
- **Quiet hours were removed** from the alerts.

## 1. In the menu bar

<div class="fig"><img src="images/menubar.png" width="420"></div>

Pacer lives in the menu bar as **two small rings**: the outer ring is the short limit (for example Claude's 5-hour session) and the inner ring is the long one (the weekly limit). There's no Dock icon.

- Rings start in your chosen color, turn **orange at 60%** and **red at 85%**.
- A **red dot** appears on the icon when any account reaches 85% (Settings → Menu bar → *Pulse rings near the limit*).
- Optional text next to the rings: your **usage %** (Claude accounts) and the **time until reset**, for the **5-hour** or the **7-day** limit.
- With several accounts, the icon can follow **the busiest account**.

### Several rings at once

<div class="fig"><img src="images/menubar-multi.png" width="320"></div>

Settings → Menu bar → *Rings in the menu bar* lets you show up to **five** ring pairs: any mix of accounts and Gemini model groups. When more than one is showing, a small color bar under each pair tells them apart, and you choose each color.

### Menu bar styles

<div class="fig"><img src="images/menubar-styles.png" width="295"></div>

Settings → Menu bar has a preview tile for each style:

- **Rings**: two rings, 5-hour outside and weekly inside.
- **Pace bar**: a bar with a tick at an even pace.
- **Sparkline**: the last 12 hours as a tiny line.
- **Pace delta**: how far ahead of or under an even pace you are, and when you'd run out.
- **Ticker**: every account's percent at a glance.

The Pace bar and Sparkline can also show the usage % and reset time as text. The red dot appears in every style.

## 2. Getting started

<div class="fig"><img src="images/welcome.png" width="260"></div>

The first time you open Pacer, choose a service to sign in to. Pacer opens that service's own login page in a window, and you sign in there as you would in a browser, including two-factor prompts.

- **ChatGPT and Gemini are in beta.** They say "(Beta)" in menus and show a beta note on their Overview.
- Pacer never sees or stores your password. It keeps only the signed-in browser session, in the app's own web storage.
- The panel opens by itself the first time Pacer runs, so you don't have to hunt for the icon.
- There is no Pacer server: nothing is sent anywhere except to the service you signed in to.

### What each service shows

| Service | Outer ring | Inner ring | Also listed |
|---|---|---|---|
| **Claude** | 5-hour session | Weekly (all models) | Weekly Opus, Weekly Sonnet, when your plan has them |
| **ChatGPT** (Beta) | The shorter limit, for example 5-hour | The longer limit, for example weekly | — |
| **Gemini** (Beta) | 5-hour limit | Weekly limit | The same two limits for each model group |

If a service reports only one limit, Pacer shows one ring.

When the **Gemini Mac app** is on your Mac, Pacer reads Gemini's numbers from it: the same groups its Usage panel shows (*Gemini Models*, *Claude and GPT models*, *Gemini 4 Argon*), with no sign-in. Without the app, Pacer signs in to gemini.google.com, which only shows the chat limits.

## 3. Overview

<div class="pair"><img src="images/overview-claude.png" width="230"><img src="images/overview-gemini.png" width="230"></div>
<div class="cap">Left: a Claude account running ahead of pace. Right: a Gemini account with three model groups.</div>

Click the rings in the menu bar to open the panel. Along the top:

- **Account chips** for every account. A red dot marks an account at 85% or more. **+** adds an account for any service.
- **Overview, History, Insights and Settings** tabs. The highlight slides to the tab you pick.

On the Overview tab:

- **Your accounts at a glance**: with more than one account, a row of small rings shows them all. Click one to switch.
- **The big rings** show the selected account, with the **time until the reset** in the middle, labeled *5-hour reset* or *weekly reset*. Click the outer ring for the 5-hour limit or the inner ring for the weekly one. This also sets which limit the menu bar text follows.
- **Pace marker**: the white tick on each ring is where an even pace would be right now. If the colored arc is past the tick, you're ahead of pace.
- **Every limit with its percent used.**
- **Pace check**: an orange card warns you when, at the current rate, you'll hit the limit before it resets (for example "in about 1h 7m, 1h 3m before the reset"). Otherwise it tells you you're on pace. It waits until a window is 10 minutes old and 5% used before judging.
- **Gemini model groups**: Gemini splits its limits into groups such as *Gemini Models*. Each group is listed with its reset times. Click a group, or use **Rings show**, to pick the group the rings follow.
- **Which account to use**: with two or more accounts that have usage, a card says which to use now (for example "Use Gemini now"). It ranks accounts by how much of their limit should still be free at reset, at the current pace. It uses the short limit, or the long one when there's no short limit. Accounts with nothing left show when they're back, and **Open** takes you to the top account's website or the Gemini app. If every account is out, the card says *Everything is tight* and which is back first.
- **Updated** time and **Refresh**. A ring at 85% or more also glows gently (not when *Reduce Motion* is on).

## 4. History

<div class="pair"><img src="images/history-7d.png" width="260"><img src="images/history-30d.png" width="260"></div>
<div class="cap">The last 7 days with one day picked, and the last 30 days.</div>

The History tab charts the **peak usage per day** for the selected account.

- Switch between **7d** and **30d**.
- Bars are green, orange or red by how close you got. A blue dashed line shows your **average** peak.
- **Hit limit** counts the days you reached 99% or more; **Busiest day** names your heaviest day.
- **Click a bar** to see that day's peak and how much you had to spare.
- Pacer keeps 30 days of history on your Mac, starting from the first launch.

## 5. Insights

<div class="pair"><img src="images/insights-plan.png" width="260"><img src="images/insights-streaks.png" width="260"></div>
<div class="cap">Left: the next 24 hours across three accounts. Right: a five-week streak for the selected account.</div>

Insights has two screens, **Plan** and **Streaks**.

### Plan

Plan looks at **every signed-in account** over the next 24 hours.

- **Timeline**: one lane per account, marked *In use*, *Locked out* (at the current pace, or already at its limit) or *Fresh* (after the limit resets).
- **Best time for a big task**: names the account with the most room left right now. It also suggests when to start a long task: right after the soonest busy account resets, outlined on the timeline as the *Best window* (up to 3 hours).
- **Heads up**: lists each account that is locked out, or on pace to run out, with the times. If none are, it says no lockouts are expected.

### Streaks

Streaks is for the **selected account** and is about the weekly limit. Weeks run Monday to Sunday.

- **Week streak**: how many finished weeks in a row stayed under the weekly limit. A week peaking under 85% is *Clean*, 85% to 99% is a *Close call* and still counts, and 99% or more is *Hit limit* and ends the streak. So does a week with no data.
- **Week strip**: the last 10 finished weeks, plus this week with a dashed outline. Hover over a week to see its date and result.
- **This week's goals**: *Stay under the weekly limit*, *Never hit the 5-hour limit* (OK, At risk or Hit) and *Use at least 50% of the week*.
- **Use it or lose it**: when a weekly limit is on course to leave 30% or more unused, a card says so, starting 12 hours into the week. **Snooze until tomorrow** hides it.

A new install shows "Your streak starts after your first full week". Streaks are kept on your Mac for good, unlike History's 30 days.

## 6. Settings

<div class="pair"><img src="images/settings-menubar.png" width="230"><img src="images/settings-rings.png" width="230"></div>

Settings has five icon tabs and opens on **Menu bar**. *Rings*, *Alerts* and *Accounts* apply to the **service of the selected account**, so Claude, ChatGPT and Gemini can each look and alert differently. The version number and **Quit Pacer** sit at the bottom of every tab.

<div class="pair"><img src="images/settings-alerts.png" width="260"><img src="images/settings-accounts.png" width="260"></div>

- **Menu bar**: the **style** tiles, *Show usage %* (when a Claude account is selected), *Show reset time next to the rings*, *Text shows* 5-hour or 7-day, *Show the busiest account* (with 2 or more accounts), *Pulse rings near the limit*, *Rings in the menu bar* (when there's more than one to choose from) and *Launch at login*.
- **Rings**: pick the outer and inner ring color from Green, Blue, Teal, Purple, Pink or Gray. Rings still turn orange, then red, as a limit fills, and the widget uses your colors too.
- **Alerts**: *Warn me at* one or more percentages, from 50% to 100% (80% and 95% to start). Click a chip to remove it, or **+** to add one. Each warning fires once per limit window. Also *Tell me when my limit resets* and *Only alert for the short limit*.
- **About**: what Pacer saves and sends (nothing leaves your Mac except the usage requests to the service you sign in to), the support email, and **Delete my data**, which signs out and removes every account and erases history, streaks and widget data. Your display settings stay.
- **Accounts**: rename each account (the nickname shows on the chips, in alerts and in the widget), **Sign out** or **Sign in**, **Remove**, or **Add … account…**. Two accounts of the same service can be signed in at once. A Gemini account read from the Gemini Mac app has nothing to sign in to, so it only has **Remove**.

## 7. Desktop widget

<div class="pair"><img src="images/widget-small.png" width="140"><img src="images/widget-medium.png" width="290"></div>

Add the Pacer widget from the macOS widget gallery. It comes in three sizes:

- **Small**: the rings for one account, with the time until reset.
- **Medium**: a bar for each of up to three accounts.
- **Large**: both limits for up to four accounts.

It uses your ring colors, updates when Pacer has new numbers (and at least every 15 minutes), and says so when an account is signed out.

## 8. Notifications

With the alert settings above, Pacer sends macOS notifications such as *"Claude Work 5-hour session at 80%"*, with the time until reset, and *"Claude Work is fresh again"* when a heavily used limit (50% or more) resets.

## 9. How fresh the numbers are

- Pacer checks **every 15 seconds while your usage is moving** (every minute for Gemini read from its website, whose page has to reload). When nothing changes, it slows to every 1, 2, 5, 10 and then 15 minutes.
- It checks straight away after you sign in, and when you click **Refresh**.
- If a service asks Pacer to slow down, it waits 30 minutes before trying that account again.
- Problems are shown in plain words: signed out, a verification check (choose Sign In), rate limited, a server error, can't reach the service, or an unexpected response. If the Gemini app is closed, Gemini shows "Can't reach the Gemini app" with an **Open Gemini** button.

## 10. Good to know

- Pacer needs macOS 14 or later.
- ChatGPT and Gemini support is in beta.
- Pacer reads the services' own usage pages, which can change without notice. If one does, you may see "Unexpected response" until Pacer is updated.
- In the Rings style, the usage % in the menu bar is for Claude accounts.
- To read the Gemini Mac app, Pacer looks in its log folder (`~/.gemini/antigravity/log`) for the local port its helper uses, then asks that helper on your Mac. It reads nothing else there.
- Without the Gemini Mac app, Gemini reset times are read from text such as "at 11:50 PM" and shown in your local time.
