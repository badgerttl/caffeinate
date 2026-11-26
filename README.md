# Caffeinate menu bar app

A coffee mug in the macOS menu bar controls `/usr/bin/caffeinate -di`. Click the mug to toggle it. A filled mug means it is on; an outlined mug means it is off. Right-click the mug to see the status, toggle it, or quit.

The app has a green coffeehouse badge in Finder. The menu bar uses a matching monochrome mug with steam when Caffeinate is on.

The `-d` and `-i` options prevent display sleep and idle system sleep while the app is on. Quitting the app stops the `caffeinate` process it started.

## Build and run

Run `./build.sh`, then open `dist/Caffeinate.app`. The build only needs the macOS Command Line Tools.

To keep it handy, drag `dist/Caffeinate.app` into Applications and add it to Login Items in System Settings.
