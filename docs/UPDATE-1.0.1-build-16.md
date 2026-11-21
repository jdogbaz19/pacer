# Pacer 1.0.1 (build 16): Update Guide

<p class="byline">Created by Brawley Developments</p>

This guide lists what changed in Pacer since the last guide, which covered **1.0.1 (build 15)**. Everything is in the app you get from the build 16 installer.

*Pictures are rendered from build 16's own screens, filled with sample numbers.*

## At a glance

- **New: problem reports.** If Pacer crashes or stops unexpectedly, it asks next time whether to email a report to the developer, so the problem can be found and fixed.
- **Privacy change:** a report is sent only if you choose to send it, from your own Mail app.

## New: problem reports

If Pacer crashes, or stops without being quit (for example you force quit it because it froze), it saves a short report on your Mac. The next time Pacer opens, it shows **Pacer quit unexpectedly** with two buttons:

- **Send Report…** opens an email to the developer in Mail, with the report attached. You can read it, add a note about what you were doing, and send it, or close it without sending.
- **Don't Send** keeps the report on your Mac and sends nothing.

Tick **Don't ask again** to stop the question. Reports are still kept, and you can send them later from Settings → About.

If Mail isn't set up, Pacer puts the report on your clipboard and opens a blank email so you can paste it in.

### What a report contains

- Pacer's version and build, the macOS version and your Mac model.
- What went wrong: the type of crash and the place in Pacer's code where it happened.
- Pacer's last steps before it stopped, such as "Check Claude" or "Claude check failed: network".

It **doesn't** include your account names or nicknames, usage numbers, web pages or sign-in details.

## Changed: Settings → About

<div class="fig"><img src="images/settings-about.png" width="250"></div>

- A new **Problem reports** section explains the above. When reports are saved, it has a button to email them: **Email the saved report…**, or **Email the latest reports** with the number of reports, up to five.
- **Privacy** now says that Pacer sends nothing to the developer unless you choose to email a problem report.
- **Saved on this Mac** now lists up to 10 problem reports. Older ones are removed.
- **Delete my data** now also erases problem reports.

## Privacy and permissions

- **No new permissions.** Reports are saved in Pacer's own storage on your Mac.
- **Nothing is sent by itself.** A report leaves your Mac only when you press Send in your own Mail window.

## Updating

Open **Pacer-1.0.1 (16).pkg** and follow the installer. It replaces the version you have, and your accounts, colors, alerts and history carry over. Problem reports work from build 16 on, so crashes in earlier builds aren't caught.
