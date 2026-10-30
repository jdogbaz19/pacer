# Pacer 1.0.1: Feature Guide

<p class="byline">Created by Brawley Developments</p>

Pacer is a menu bar app for macOS 14 or later that keeps an eye on your AI plan limits for **Claude**, **ChatGPT** and **Gemini**. It reads the same usage numbers each service shows on its own website, and adds a pace check, history, alerts, ring colors and a desktop widget.

*Every picture in this guide is rendered from Pacer 1.0.1's own screens, filled with sample numbers.*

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
- **New Settings** with four icon tabs: Rings, Alerts, Menu bar and Accounts.
- **ChatGPT and Gemini are marked Beta.**
- **Quiet hours were removed** from the alerts.

## 1. In the menu bar

<div class="fig"><img src="images/menubar.png" width="420"></div>

Pacer lives in the menu bar as **two small rings**: the outer ring is the short limit (for example Claude's 5-hour session) and the inner ring is the long one (the weekly limit). There's no Dock icon.

- Rings start in your chosen color, turn **orange at 60%** and **red at 85%**.
- A **red dot** appears on the icon when any account reaches 85% (Settings → Menu bar → *Pulse rings near the limit*).
- Optional text next to the rings: your **usage %** (Claude accounts) and the **time until reset**, for the **5-hour** or the **7-day** limit.
- With several accounts, the icon can follow **the busiest account**.

## 2. Getting started

<div class="fig"><img src="images/welcome.png" width="260"></div>

The first time you open Pacer, choose a service to sign in to. Pacer opens that service's own login page in a window, and you sign in there as you would in a browser, including two-factor prompts.

- **ChatGPT and Gemini are in beta.** They say "(Beta)" in menus and show a beta note on their Overview.
- Pacer never sees or stores your password. It keeps only the signed-in browser session, in the app's own web storage.
- There is no Pacer server: nothing is sent anywhere except to the service you signed in to.

### What each service shows

| Service | Outer ring | Inner ring | Also listed |
|---|---|---|---|
| **Claude** | 5-hour session | Weekly (all models) | Weekly Opus, Weekly Sonnet, when your plan has them |
| **ChatGPT** (Beta) | The shorter limit, for example 5-hour | The longer limit, for example weekly | — |
| **Gemini** (Beta) | 5-hour limit | Weekly limit | The same two limits for each model group |

If a service reports only one limit, Pacer shows one ring.

## 3. Overview

<div class="pair"><img src="images/overview-claude.png" width="260"><img src="images/overview-gemini.png" width="260"></div>
<div class="cap">Left: a Claude account running ahead of pace. Right: a Gemini account with two model groups.</div>

Click the rings in the menu bar to open the panel. Along the top:

- **Account chips** for every account. A red dot marks an account at 85% or more. **+** adds an account for any service.
- **Overview, History and Settings** tabs. The highlight slides to the tab you pick.

On the Overview tab:

- **Your accounts at a glance**: with more than one account, a row of small rings shows them all. Click one to switch.
- **The big rings** show the selected account, with the **time until the reset** in the middle.
- **Pace marker**: the white tick on each ring is where an even pace would be right now. If the colored arc is past the tick, you're ahead of pace.
- **Every limit with its percent used.**
- **Pace check**: an orange card warns you when, at the current rate, you'll hit the limit before it resets (for example "in about 1h 7m, 63 minutes before the reset"). Otherwise it tells you you're on pace. It waits until a window is 10 minutes old and 5% used before judging.
- **Gemini model groups**: Gemini splits its limits into groups such as *Gemini Models*. Each group is listed with its reset times, and **Rings show** picks the group the rings follow.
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

## 5. Settings

Settings has four icon tabs and opens on **Menu bar**. *Rings*, *Alerts* and *Accounts* apply to the **service of the selected account**, so Claude, ChatGPT and Gemini can each look and alert differently. The version number and **Quit Pacer** sit at the bottom of every tab.

<div class="pair"><img src="images/settings-menubar.png" width="260"><img src="images/settings-rings.png" width="260"></div>
<div class="pair"><img src="images/settings-alerts.png" width="260"><img src="images/settings-accounts.png" width="260"></div>

- **Menu bar**: *Show usage %* (Claude), *Show reset time next to the rings*, *Text shows* 5-hour or 7-day, *Show the busiest account* (with 2 or more accounts), *Pulse rings near the limit* and *Launch at login*.
- **Rings**: pick the outer and inner ring color from Green, Blue, Teal, Purple, Pink or Gray. Rings still turn orange, then red, as a limit fills, and the widget uses your colors too.
- **Alerts**: *Warn me at* one or more percentages, from 50% to 100% (80% and 95% to start). Click a chip to remove it, or **+** to add one. Each warning fires once per limit window. Also *Tell me when my limit resets* and *Only alert for the short limit*.
- **Accounts**: rename each account (the nickname shows on the chips, in alerts and in the widget), **Sign out** or **Sign in**, **Remove**, or **Add … account…**. Two accounts of the same service can be signed in at once.

## 6. Desktop widget

<div class="pair"><img src="images/widget-small.png" width="140"><img src="images/widget-medium.png" width="290"></div>

Add the Pacer widget from the macOS widget gallery. It comes in three sizes:

- **Small**: the rings for one account, with the time until reset.
- **Medium**: a bar for each of up to three accounts.
- **Large**: both limits for up to four accounts.

It uses your ring colors, updates when Pacer has new numbers (and at least every 15 minutes), and says so when an account is signed out.

## 7. Notifications

With the alert settings above, Pacer sends macOS notifications such as *"Claude Work 5-hour session at 80%"*, with the time until reset, and *"Claude Work is fresh again"* when a heavily used limit (50% or more) resets.

## 8. How fresh the numbers are

- Pacer checks **every 15 seconds while your usage is moving** (every minute for Gemini, whose page has to reload). When nothing changes, it slows to every 1, 2, 5, 10 and then 15 minutes.
- It checks straight away after you sign in, and when you click **Refresh**.
- If a service asks Pacer to slow down, it waits 30 minutes before trying that account again.
- Problems are shown in plain words: signed out, a verification check (choose Sign In), rate limited, a server error, can't reach the service, or an unexpected response.

## 9. Good to know

- Pacer needs macOS 14 or later.
- ChatGPT and Gemini support is in beta.
- Pacer reads the services' own usage pages, which can change without notice. If one does, you may see "Unexpected response" until Pacer is updated.
- The usage % in the menu bar is for Claude accounts.
- Gemini reset times are read from text such as "at 11:50 PM" and shown in your local time.
