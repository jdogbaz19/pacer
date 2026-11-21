# Pacer 1.0.2 (build 20): Update Guide

<p class="byline">Created by Brawley Developments</p>

This guide lists what changed in Pacer since the last guide, which covered **1.0.1 (build 16)**. Everything is in the app you get from the build 20 installer.

## At a glance

- **New: automatic updates.** Pacer checks for new versions by itself and installs them when you say so.
- **Changed: ChatGPT and Gemini are no longer beta.** The Beta tags and notes are gone.
- **Privacy change:** Pacer now contacts GitHub, once a day, to ask whether a new version exists.

## New: automatic updates

Pacer checks once a day for a new version. When there is one, a window shows what's new, with **Install Update**, **Remind Me Later** and **Skip This Version**. Pacer downloads the update, checks that it is signed by the developer, replaces itself and reopens.

In **Settings → General**:

- **Check for updates automatically** turns the daily check on or off.
- **Check for update** checks right now. It shows the version and build you are running, for example 1.0.2 (20).

The first time you update, you install build 20 from the installer as usual. After that, updates come on their own.

## Changed: ChatGPT and Gemini

ChatGPT and Gemini work well enough to leave beta. Pacer no longer shows "Beta" next to them in Settings, on the account's overview, or in the add-account menus, and the "still in beta testing" note on the welcome screen is gone.

## Privacy and permissions

- **One new connection.** The update check asks github.com for a small file listing the latest version. It sends no account names, usage numbers or sign-in details. Turn it off with **Check for updates automatically**.
- **No new macOS permissions.**

## Updating

Open **Pacer-1.0.2 (20).pkg** and follow the installer. It replaces the version you have, and your accounts, colors, alerts and history carry over. Builds before 18 can't update themselves, so install this one by hand.
