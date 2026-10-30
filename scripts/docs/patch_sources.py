# Patches the copies of Pacer's sources that Shots.swift is compiled with, so views can be filled with sample
# data and opened on a chosen page. Only the copies in build/docs are changed. If a line here no longer
# matches, the app code changed: update the pattern to match the new code. Usage: patch_sources.py <src folder>
import os, sys

src = sys.argv[1]
patches = {
    "UsageStore.swift": [
        ("@Published private(set) var accounts", "@Published var accounts"),
        ("@Published private(set) var states", "@Published var states"),
        ("@Published private(set) var historySamples", "@Published var historySamples"),
        # No notifications prompt, timers or network checks while rendering.
        ("        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }\n"
         "        ticker = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in\n"
         "            Task { @MainActor in self?.tick() }\n"
         "        }\n"
         "        tick()\n", ""),
    ],
    "PanelView.swift": [
        ("@State private var page = Page.overview", "@State private var page = Shot.page"),
        ("@State private var days = 7", "@State private var days = Shot.days"),
        ("@State private var picked: Date?", "@State private var picked: Date? = Shot.picked"),
        ("@State private var tab = SettingsTab.menuBar", "@State private var tab = Shot.tab"),
    ],
    "PacerWidget.swift": [("@main\n", "")],
}
failed = False
for name, pairs in patches.items():
    path = os.path.join(src, name)
    text = open(path).read()
    for old, new in pairs:
        if old not in text:
            print(f"patch_sources: {name} no longer contains:\n{old}", file=sys.stderr)
            failed = True
        text = text.replace(old, new, 1)
    open(path, "w").write(text)
sys.exit(1 if failed else 0)
