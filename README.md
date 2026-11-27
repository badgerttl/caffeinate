# Caffeinate menu bar app

A coffee mug in the macOS menu bar controls `/usr/bin/caffeinate`. Click the mug to toggle it. An outlined mug means there is no active wake request; a filled, steaming mug means Caffeinate is keeping the Mac awake. Right-click for options.

The app has a green coffeehouse badge in Finder. The menu bar uses a matching monochrome mug.

"Keep Mac awake" uses `-i`, allowing the display to turn off while preventing idle system sleep. "Keep screen on" uses `-di` to prevent both display and idle system sleep. Locking is controlled separately by macOS Lock Screen settings. Caffeinate does not change those settings.

## Timed wake

Choose 30 minutes, 1 hour, 2 hours, until turned off, or Custom under "Stop after", then click the mug to start. Custom accepts 1 to 10,080 whole minutes, up to seven days. The main menu shows the selected duration and marks timed durations with a checkmark. The duration is saved across launches.

Selecting another duration while manual wake or app-based wake is enabled starts or restarts the countdown. The menu bar shows the remaining time. The status row and tooltip identify manual wake, timed wake with its remaining time, and any apps currently requesting wake. When the countdown ends, timed wake stops. An enabled app rule can still keep the Mac awake.

## App-based wake

Choose one or more `.app` bundles under "App-based wake > Choose apps…". Adding apps enables the rule. Caffeinate stays awake while any selected app is open, including in the background, and releases that request when the last selected app quits. Apps count as open until they quit, even if their windows are closed or another app is in front. This checks app lifetime, not whether a meeting, download, or terminal command is active.

A checkmark beside "App-based wake" in the main menu shows whether the rule is enabled, including while it waits for a selected app to open. The selected list and enabled setting are saved. An enabled rule resumes on launch.

When a selected app opens, its rule replaces indefinite manual wake, so closing the last selected app releases wake. Explicit timed wake can continue alongside app-based wake.

The submenu always lists all saved apps with their icons, including while the rule is disabled. Open apps have an "open" marker. Only running apps with the rule enabled appear as wake sources in the main status and tooltip. Disable the rule to pause it, or click the × beside any saved app to remove it.

Click the mug or choose "Turn off all wake sessions" to stop manual wake and disable app-based wake. The selected app list remains saved. Manual and timed wake follow the selected duration and are off on launch. Quitting releases the wake request; the child process also exits if its parent app is killed.

## Daily awake time

The menu shows how long Caffeinate kept the Mac awake today. Overlapping wake requests count time once. Awake time excludes system sleep and splits at local midnight. Totals are saved locally every 15 seconds, on actions, and when quitting. They survive relaunch. Force-quitting can lose up to 15 seconds of recent time.

## Launch at login

Toggle "Launch at login" in the main menu. Its checkmark reflects the macOS setting. If macOS requires approval, the menu shows "approval needed" and offers "Allow launch at login…" to open Login Items settings. Manual and timed wake are off on launch; enabled app rules resume.

## Build and run

Run `./build.sh`, then open `dist/Caffeinate.app`. The build only needs the macOS Command Line Tools. Run `sh scripts/test.sh` for the clock-driven activity checks.

To keep it handy, drag `dist/Caffeinate.app` into Applications, launch that copy, and enable "Launch at login" in its menu.
