# Pacer 1.0.2 (build 24): Update Guide

<p class="byline">Created by Brawley Developments</p>

This guide lists what changed in Pacer since the last guide, which covered **1.0.2 (build 23)**. Everything is in the app you get from the build 24 installer, or from **Check for update** in Settings.

*Pictures are rendered from build 24's own screens, filled with sample numbers.*

## At a glance

- **New: Fable usage.** Claude's separate Fable limit now shows up in Pacer, with its own percent and reset time.
- **New: choose what the rings show.** For a Claude account, pick which limit the outer ring and the inner ring show, for example Fable and the 5-hour limit, or Fable and the weekly limit.

## New: Fable usage

<div class="fig"><img src="images/home-claude.png" width="250"></div>

Claude now gives Fable its own weekly limit, separate from your other usage. Click a Claude card and you'll see **Weekly Fable** listed with its percent and how long until it resets, next to any other per-model limit Claude reports (such as Weekly Sonnet). It's always listed, even when it isn't on a ring.

## New: choose what the two rings show

Pacer still shows two rings per account. For a Claude account you can now choose what each one shows:

- Click the Claude card, then use **Outer ring** and **Inner ring** under the limits. Each lists every limit Claude reports: **5-hour session**, **Weekly (all models)**, **Weekly Fable** and any others.
- Picking the limit the other ring already shows swaps the two.
- The same choice is in **Settings → Rings in the menu bar**, under **What the rings show**.

<div class="fig"><img src="images/settings-rings.png" width="250"></div>

Your choice carries through everywhere: the menu bar rings, the bars on the card, the pace check, alerts and the desktop widget. A Fable bar is labeled **Fable** (not "7d"), and warnings say "weekly Fable limit" so it isn't mixed up with the all-models weekly limit.

The default is unchanged: the 5-hour limit outside and the weekly limit inside. History and streaks keep tracking the 5-hour and weekly limits, whatever the rings show, so switching rings doesn't change your charts or your streak.

## Privacy and permissions

- **No new permissions.** Pacer reads the same Claude usage page as before and connects to the same places as build 23.

## Updating

Open Pacer's **Settings → Check for update** and choose Install Update. Otherwise open **Pacer-1.0.2 (24).pkg** and follow the installer. Your accounts, colors, alerts, history and streaks carry over. If you go back to an older build, its rings return to the 5-hour and weekly limits.
