# Pacer privacy

Pacer is made by Brawley Developments. Questions: brawleydevelopments@gmail.com

- **No server, no analytics.** Pacer has no server of its own, no analytics and no ads. It sends nothing to its developer unless you choose to email a problem report. The one exception is the update check: once a day Pacer asks github.com for a file listing the latest version. It sends no account or usage information, and you can turn it off in Settings.
- **Problem reports.** If Pacer crashes or stops unexpectedly, it saves a report on your Mac and asks on the next launch whether to email it to the developer. A report has the app and macOS versions, your Mac model, the crash details and Pacer's last steps (which service it was checking, and any error). It doesn't include account names, usage numbers, page contents or sign-in details. The email opens in your own Mail app so you can read it before sending, and nothing is sent if you don't.
- **Your sign-in.** You sign in on the service's own page (claude.ai, chatgpt.com or gemini.google.com). Pacer never sees or stores your password. Your sign-in cookies stay in macOS web storage on your Mac. A Gemini account read from the Gemini Mac app uses that app's local data instead: Pacer reads the small file the app's helper writes for local tools (`~/.gemini/antigravity/daemon/`) to find its port and access key, and asks that helper on your Mac for the usage numbers. The key is used only for that call and never stored or sent anywhere else.
- **What Pacer asks for.** Pacer asks the service you signed in to for your usage numbers only. Those requests go straight from your Mac to that service.
- **What is saved on your Mac.** Account names, 30 days of usage history, each week's peak usage for Streaks (kept until you delete it), a small file the desktop widget reads, and up to 10 problem reports.
- **Deleting it.** Settings → About → **Delete my data** signs out and removes every account and erases history, streaks, widget data and problem reports. Removing the app leaves nothing else running.
- **Not affiliated.** Pacer is independent and is not affiliated with or endorsed by Anthropic, OpenAI or Google.
