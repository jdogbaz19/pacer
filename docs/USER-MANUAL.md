# Pacer 1.0.2: User Manual

<p class="byline">Created by Brawley Developments</p>

**Never get cut off mid-task again.** Pacer lives in your Mac's menu bar and shows how much of your **Claude**, **ChatGPT** and **Gemini** plan you've used, and whether you're on pace to run out before it resets.

<div class="fig"><img src="images/menubar.png" width="420"></div>

## Why Pacer

AI plans have limits that reset every few hours and every week. The only way to see where you stand is to open each service's settings page and dig. By then you've usually hit the wall: a long task stops halfway, or you realise you left half the week's quota unused.

Pacer puts the answer one glance away, and goes further. It tells you **when you'd run out at your current rate**, **which account to use right now**, and **the best time to start something big**.

- **Always in view.** Two small rings in the menu bar: the outer ring is your short limit (for example Claude's 5-hour session) and the inner ring is the weekly limit. For Claude you can choose other limits instead, such as Fable. They go green, then orange, then red.
- **Knows your pace.** A tick on each bar shows where an even pace would be. If the colored bar is past it, you're using quota fast, and Pacer says when you'd hit the limit at that rate.
- **All your accounts together.** Sign in to several, even two of the same service, and see them side by side.
- **Plans your day.** A 24-hour timeline shows when each account is free or locked out.
- **Private by design.** Pacer never sees your password, and nothing leaves your Mac unless you choose to send a problem report. The only other connection is a daily check for a new version.

<div class="pair"><img src="images/home-claude.png" width="230"><img src="images/details-plan.png" width="230"></div>
<div class="cap">The overview (left) and the 24-hour Plan (right). The numbers in these pictures are samples.</div>

## What you need

- A Mac running **macOS 14 or later**.
- An account with at least one of **Claude**, **ChatGPT** or **Gemini** (the Gemini Mac app, or Gemini chat on gemini.google.com).

## Getting started

1. **Install.** Open the installer (`Pacer-1.0.2.pkg`) and follow the steps. Pacer has no Dock icon. It lives in the menu bar.
2. **Open Pacer.** The first time, its panel opens by itself. If it doesn't, click the rings in the menu bar.
3. **Sign in.** Choose your service. Pacer opens that service's own login page in a window, and you sign in there as you would in a browser, two-factor prompts included. Pacer never sees or stores your password.
4. **Done.** Your usage appears within seconds. Add more accounts any time with the **+** at the bottom of the panel.

<div class="fig"><img src="images/welcome.png" width="240"></div>

**Gemini tip:** if the **Gemini Mac app** is installed, Pacer reads Gemini's numbers straight from it, with no sign-in, and shows every model group the app shows.

**Gemini Chat:** the chat limits on gemini.google.com are a separate quota from the app's model groups. Add **Gemini Chat** with the **+** button and sign in to Google once to see them as their own card: a 5-hour limit and a weekly limit.

## Using Pacer

Click the rings in the menu bar to open the panel. It opens on the **overview**, a card for each account. **History & plan** opens the details for an account, and the gear button opens **Settings**. **‹ Overview** at the top takes you back.

### The overview: where you stand right now

<div class="pair"><img src="images/home-claude.png" width="230"><img src="images/home-gemini.png" width="230"></div>

- **The headline** at the top sums up all your accounts: which one runs out first at its current pace, which one has room, or that everything is on pace. A colored dot shows how urgent it is. If Pacer can't get usage for an account, the headline says so.
- **Each card** shows an account's percent used and the time until its limit resets, with a bar for each limit: **5h** for the 5-hour limit and **7d** for the weekly one. Bars go green, then orange, then red.
- **The reset time**: under the bars, each card says the clock time its 5-hour window starts over, for example "5-hour window resets at 11:40 PM".
- **The pace tick** on each bar shows where an even pace would be right now. Past the tick means you're using quota faster than that.
- **Click a card** to open it: a pace check warns you when, at your current rate, you'll hit the limit before it resets, and says when it resets. You also see any extra limits (such as Claude's **Weekly Fable** and Weekly Sonnet limits) and the **History & plan** button.
- **Choose what Claude's rings show**: an open Claude card has **Outer ring** and **Inner ring** menus. Pick any limit Claude reports, for example Fable outside and the 5-hour limit inside. A checkmark shows which limit each ring is using. The menu bar, bars, pace check, alerts and widget all follow your choice. Picking the limit the other ring shows swaps them. History and streaks always track the 5-hour and weekly limits.
- **Gemini model groups**: a Gemini card lists the groups from the Gemini app (*Gemini Models*, *Claude and GPT models*, *Gemini 4 Argon*). Click one to make the bars and menu bar ring follow it.
- **+** adds an account, **Refresh** checks right away, and the gear opens Settings.

### History & plan

<div class="pair"><img src="images/details-history-7d.png" width="230"><img src="images/details-streaks.png" width="230"></div>

The details screen has three parts. The button at the top right switches between accounts.

- **History**: a chart of your **peak usage for each day**, for 7 or 30 days, with an average line. Click a bar to see that day's peak and how much you had to spare. It also counts how many days you hit your limit and names your busiest day.
- **Plan**: the next 24 hours for all your accounts: who's in use, who's locked out and when quota comes back. It names the best time to start a big task, and warns you about accounts on course to run out.
- **Streaks**: how many weeks in a row you stayed under the weekly limit, with goals for this week and a nudge when you're on course to leave a lot of quota unused.

### Settings: make it yours

<div class="pair"><img src="images/settings.png" width="230"><img src="images/settings-menubar.png" width="230"></div>

- **Style and text**: pick a menu bar look: **Rings**, **Pace bar**, **Sparkline**, **Pace delta** or **Ticker**. Rings, Pace bar and Sparkline can show your usage % and the time until reset next to them, for the 5-hour or 7-day limit.
- **Rings in the menu bar**: choose up to five accounts or Gemini model groups to show at once, each with its own color tag. **What the rings show** lets you pick each Claude account's outer and inner ring here too.
- **Alerts**: choose the percentages that warn you, and get told when a limit resets, for each service.
- **Ring colors**: pick the colors for each service. The widget uses them too.
- **Accounts**: click an account to give it a nickname, sign in or out, or remove it. **Add account…** adds another.
- **General**: **Launch at login**, **Pulse near the limit**, automatic update checks, **Check for update**, and **About and privacy**: what Pacer saves and sends, problem reports you can email to the developer, how to contact the developer, and **Delete my data**.

<div class="pair"><img src="images/menubar-multi.png" width="300"></div>

#### The menu bar styles

<div class="fig"><img src="images/menubar-styles.png" width="295"></div>

### The desktop widget

<div class="pair"><img src="images/widget-small.png" width="140"><img src="images/widget-medium.png" width="290"></div>

Add the Pacer widget from the macOS widget gallery to keep your rings on your desktop. It comes in small, medium and large sizes and uses the ring colors you chose.

### Alerts

Pacer sends a macOS notification when an account reaches a percentage you chose (80% and 95% to start), with the time until it resets, and tells you when a heavily used limit is fresh again. With **Pulse near the limit** on, the menu bar rings glow and a red dot appears when an account reaches 85%.

## How fresh are the numbers?

Pacer checks **every 15 seconds while your usage is moving**, and slows down when it's quiet. Click **Refresh** to check at once. Problems are shown in plain words, such as "Signed out" or "Can't reach claude.ai". Right after a limit resets, Pacer checks again so the fresh numbers show up quickly.

## Privacy and safety

Settings → **About and privacy** lists all of this inside the app.

- **No passwords.** You sign in on the service's own website, and Pacer keeps only the signed-in session, in its own storage on your Mac.
- **No Pacer server.** Usage checks go only to the service you signed in to, and nothing else leaves your Mac unless you send it, apart from a daily check for new versions that you can turn off in Settings.
- **Problem reports are your call.** If Pacer crashes or stops unexpectedly, it asks next time whether to email a report to the developer. You see the email in Mail first, and it never includes your accounts, usage or sign-in details.
- **Your history stays on your Mac**, and **Delete my data** erases it, along with your accounts, streaks and problem reports, whenever you like. Your display settings (colors, menu bar style, alert percentages) stay.

## Questions

**Does it work with free plans?** It shows whatever limits your service reports. If a service shows only one limit, Pacer shows one bar.

**Why does it say "Unexpected response"?** Pacer reads the services' own usage pages, which can change without notice. When that happens, Pacer needs an update.

**Can I use two accounts of the same service?** Yes. A second account gets a numbered name (for example "Claude 2"); give each a nickname in Settings so you can tell them apart.

**How do I quit?** Settings → **Quit Pacer**. To start it with your Mac, turn on **Launch at login** under Settings → General.

<p class="byline">Pacer 1.0.2 · Created by Brawley Developments</p>
