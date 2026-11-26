# Caffeinate menu bar app

A coffee mug in the macOS menu bar controls `/usr/bin/caffeinate`. Click the mug to toggle the last selected mode. An outlined mug means it is off; a filled, steaming mug means it is on. Right-click the mug to see the active mode, change it, set a timer, turn it off, or quit.

The app has a green coffeehouse badge in Finder. The menu bar uses a matching monochrome mug.

"Keep Mac awake" is the default and uses `-i`, allowing the display to turn off while preventing idle system sleep. "Keep screen on" uses `-di` to prevent both display and idle system sleep. Timers of 30 minutes, 1 hour, or 2 hours stop Caffeinate automatically. Selecting a new timer while active restarts the countdown. The chosen mode and timer are saved for the next launch, but Caffeinate starts off. Quitting stops the process it started.

Locking is controlled separately by macOS Lock Screen settings. Caffeinate does not change those settings.

## Build and run

Run `./build.sh`, then open `dist/Caffeinate.app`. The build only needs the macOS Command Line Tools.

To keep it handy, drag `dist/Caffeinate.app` into Applications and add it to Login Items in System Settings.
