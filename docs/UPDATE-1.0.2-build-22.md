# Pacer 1.0.2 (build 22): Update Guide

<p class="byline">Created by Brawley Developments</p>

This guide lists what changed in Pacer since the last guide, which covered **1.0.2 (build 21)**. Everything is in the app you get from the build 22 installer, or from **Check for update** in Settings.

## At a glance

- **Fixed: Gemini** showed "Can't reach the Gemini app" even with the app open. Its usage shows again.
- **New: Gemini Chat**, the chat limits from gemini.google.com, as its own service.
- **Permission change:** Pacer can now read one more folder the Gemini app uses, `~/.gemini/antigravity/daemon/`.

## Fixed: Gemini

A recent Gemini Mac app update changed how its background helper lets other apps ask for usage, so Pacer couldn't get the numbers and said **Can't reach the Gemini app**. Pacer now uses the new way, and the model groups show again: *Gemini Models*, *Claude and GPT models* and *Gemini 4 Argon*, each with its 5-hour and weekly limits.

If the Gemini app changes this again, Pacer says **The Gemini app didn't share its usage** instead of saying it can't reach the app. Quitting and reopening the Gemini app usually helps.

## New: Gemini Chat

Gemini has two separate sets of limits:

- **Gemini**: the model groups in the Gemini Mac app's Usage panel, read from the app.
- **Gemini Chat**: the chat limits on gemini.google.com/usage, a 5-hour limit ("Current usage") and a weekly limit.

To add Gemini Chat, click **+** and choose **Gemini Chat**, then sign in to Google in the window Pacer opens. It works like any other account: its own rings, alerts, colors and history. In the menu bar Ticker it's called **GemChat**.

## Privacy and permissions

- **Permission change:** Pacer can now read, but not change, the folder `~/.gemini/antigravity/daemon/`. The Gemini app's helper writes a small file there for local tools, with the port it listens on and an access key. Pacer uses them only to ask that helper, on your Mac, for your usage numbers. The key is never stored or sent anywhere else.
- **Gemini Chat** signs in on Google's own page, like the other services. Pacer never sees your password.

## Updating

Open Pacer's **Settings → Check for update** and choose Install Update. Otherwise open **Pacer-1.0.2 (22).pkg** and follow the installer. Your accounts, colors, alerts and history carry over.
