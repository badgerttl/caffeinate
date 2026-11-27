import AppKit
import ServiceManagement
import UniformTypeIdentifiers

private enum WakeMode: String, CaseIterable {
    case mac
    case screen

    var title: String {
        switch self {
        case .mac: "Keep Mac awake"
        case .screen: "Keep screen on"
        }
    }

    var arguments: [String] {
        switch self {
        case .mac: ["-i"]
        case .screen: ["-di"]
        }
    }
}

private enum TimerPreset: Int, CaseIterable {
    case untilTurnedOff = 0
    case thirtyMinutes = 1800
    case oneHour = 3600
    case twoHours = 7200

    var title: String {
        switch self {
        case .untilTurnedOff: "Until turned off"
        case .thirtyMinutes: "30 minutes"
        case .oneHour: "1 hour"
        case .twoHours: "2 hours"
        }
    }
}

private struct TrackedApplication: Codable {
    let bundleID: String
    let name: String
}

@MainActor
final class CaffeinateApp: NSObject, NSApplicationDelegate {
    private let defaults = UserDefaults.standard
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var caffeinateProcess: Process?
    private var activeMode: WakeMode?
    private var selectedMode = WakeMode(rawValue: UserDefaults.standard.string(forKey: "selectedMode") ?? "") ?? .mac
    private var selectedDuration = WakeDuration(seconds: UserDefaults.standard.integer(forKey: "selectedTimer"))
    private var timerItems: [TimerPreset: NSMenuItem] = [:]
    private var saveTicks = 0
    private var activity = ActivityState(now: Date())
    private var trackedApps: [TrackedApplication] = []
    private var runningAppIDs: Set<String> = []
    private var appMenuSnapshot: [String] = []

    private var currentAppMenuSnapshot: [String] {
        [String(activity.appWakeEnabled)] + trackedApps.map {
            $0.bundleID + (runningAppIDs.contains($0.bundleID) ? ":open" : ":closed")
        }
    }
    private var ticker: Timer?
    private var sleeping = false
    private var processError: String?
    private let menu = NSMenu()
    private let appMenu = NSMenu()
    private let customDurationItem = NSMenuItem(title: "Custom…", action: nil, keyEquivalent: "")
    private let loginItem = NSMenuItem(title: "Launch at login", action: nil, keyEquivalent: "")
    private let loginSettingsItem = NSMenuItem(title: "Allow launch at login…", action: nil, keyEquivalent: "")
    private let stopAfterItem = NSMenuItem(title: "Stop after", action: nil, keyEquivalent: "")
    private let appsItem = NSMenuItem(title: "App-based wake", action: nil, keyEquivalent: "")
    private let stateItem = NSMenuItem(title: "Caffeinate is off", action: nil, keyEquivalent: "")
    private let toggleItem = NSMenuItem(title: "Turn on", action: nil, keyEquivalent: "")
    private let awakeStatsItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private var modeItems: [WakeMode: NSMenuItem] = [:]

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        if let data = defaults.data(forKey: "dailyStats"), let stats = try? JSONDecoder().decode([String: DailyStats].self, from: data) {
            activity = ActivityState(now: Date(), stats: stats)
        }
        if let data = defaults.data(forKey: "trackedApps"), let apps = try? JSONDecoder().decode([TrackedApplication].self, from: data) {
            trackedApps = apps
        }
        activity.appWakeEnabled = defaults.bool(forKey: "appWakeEnabled")

        guard let button = statusItem.button else { return }
        button.target = self
        button.action = #selector(statusItemClicked)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        menu.autoenablesItems = false
        menu.addItem(stateItem)
        configure(toggleItem, action: #selector(toggle), in: menu)
        menu.addItem(.separator())
        for mode in WakeMode.allCases {
            let item = addItem(mode.title, action: #selector(selectMode(_:)), to: menu)
            item.representedObject = mode.rawValue
            modeItems[mode] = item
        }
        menu.addItem(.separator())
        let timerMenu = NSMenu()
        timerMenu.autoenablesItems = false
        stopAfterItem.submenu = timerMenu
        menu.addItem(stopAfterItem)
        for timer in TimerPreset.allCases {
            let item = addItem(timer.title, action: #selector(selectTimer(_:)), to: timerMenu)
            item.representedObject = timer.rawValue
            timerItems[timer] = item
        }
        timerMenu.addItem(.separator())
        configure(customDurationItem, action: #selector(selectCustomDuration), in: timerMenu)
        menu.addItem(.separator())
        appMenu.autoenablesItems = false
        appsItem.submenu = appMenu
        menu.addItem(appsItem)
        rebuildAppMenu()

        menu.addItem(.separator())
        menu.addItem(awakeStatsItem)
        menu.addItem(.separator())
        configure(loginItem, action: #selector(toggleLaunchAtLogin), in: menu)
        configure(loginSettingsItem, action: #selector(openLoginSettings), in: menu)
        menu.addItem(.separator())
        addItem("Quit Caffeinate", action: #selector(quit), to: menu)

        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            workspace.addObserver(self, selector: #selector(appsChanged), name: name, object: nil)
        }
        workspace.addObserver(self, selector: #selector(willSleep), name: NSWorkspace.willSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        updateRunningApps()
        reconcile(now: Date())
        let timer = Timer(timeInterval: 1, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }

    func applicationWillTerminate(_ notification: Notification) {
        activity.advance(now: Date())
        save()
        ticker?.invalidate()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        stopProcess()
    }

    @discardableResult private func addItem(_ title: String, action: Selector, to menu: NSMenu) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        configure(item, action: action, in: menu)
        return item
    }

    private func configure(_ item: NSMenuItem, action: Selector, in menu: NSMenu) {
        item.action = action
        item.target = self
        menu.addItem(item)
    }

    private func submenu(_ title: String, in menu: NSMenu) -> NSMenu {
        let child = NSMenu()
        child.autoenablesItems = false
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = child
        menu.addItem(item)
        return child
    }

    @objc private func statusItemClicked() {
        if NSApp.currentEvent?.type == .rightMouseUp {
            tick()
            rebuildAppMenu()
            menu.popUp(positioning: nil, at: .zero, in: statusItem.button)
        } else { toggle() }
    }

    private func change(_ action: (inout ActivityState, Date) -> Void) {
        let now = Date()
        activity.advance(now: now)
        action(&activity, now)
        processError = nil
        reconcile(now: now)
        save()
    }

    @objc private func tick() {
        guard !sleeping else { return }
        let now = Date()
        activity.advance(now: now)
        updateRunningApps()
        reconcile(now: now)
        saveTicks += 1
        if saveTicks >= 15 { save(); saveTicks = 0 }
    }

    @objc private func toggle() {
        let stop = activity.hasSession || caffeinateProcess != nil
        change { state, now in
            if stop { state.stopAll() } else { state.startManual(seconds: selectedDuration.seconds, now: now) }
        }
    }

    @objc private func selectMode(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let mode = WakeMode(rawValue: raw) else { return }
        selectedMode = mode
        defaults.set(raw, forKey: "selectedMode")
        change { state, now in
            if !state.hasSession { state.startManual(seconds: selectedDuration.seconds, now: now) }
        }
    }

    private func setDuration(_ duration: WakeDuration) {
        selectedDuration = duration
        defaults.set(duration.seconds, forKey: "selectedTimer")
        change { state, now in
            if state.hasSession { state.startManual(seconds: duration.seconds, now: now) }
        }
    }

    @objc private func selectTimer(_ sender: NSMenuItem) {
        guard let seconds = sender.representedObject as? Int,
              TimerPreset(rawValue: seconds) != nil else { return }
        setDuration(WakeDuration(seconds: seconds))
    }

    @objc private func selectCustomDuration() {
        let alert = NSAlert()
        alert.messageText = "Keep awake for how many minutes?"
        alert.informativeText = "Enter a whole number from 1 to \(WakeDuration.maximumMinutes)."
        alert.addButton(withTitle: "Set duration")
        alert.addButton(withTitle: "Cancel")
        let input = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        input.stringValue = String(selectedDuration.seconds > 0 ? selectedDuration.seconds / 60 : 30)
        input.setAccessibilityLabel("Duration in minutes")
        alert.accessoryView = input
        alert.window.initialFirstResponder = input
        NSApp.activate(ignoringOtherApps: true)
        while alert.runModal() == .alertFirstButtonReturn {
            guard let duration = WakeDuration(minutesText: input.stringValue) else {
                alert.informativeText = "Use a whole number from 1 to \(WakeDuration.maximumMinutes) minutes."
                continue
            }
            setDuration(duration)
            return
        }
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            switch SMAppService.mainApp.status {
            case .enabled, .requiresApproval: try SMAppService.mainApp.unregister()
            default: try SMAppService.mainApp.register()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Could not change launch at login"
            alert.informativeText = error.localizedDescription
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
        updateAppearance()
    }

    @objc private func openLoginSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    @objc private func toggleAppWake() {
        change { state, _ in state.appWakeEnabled.toggle() }
        rebuildAppMenu()
    }

    @objc private func chooseApps() {
        let panel = NSOpenPanel()
        panel.title = "Choose apps to keep your Mac awake"
        panel.prompt = "Add apps"
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            guard let bundle = Bundle(url: url), let id = bundle.bundleIdentifier,
                  id != Bundle.main.bundleIdentifier, !trackedApps.contains(where: { $0.bundleID == id }) else { continue }
            let name = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
                ?? url.deletingPathExtension().lastPathComponent
            trackedApps.append(TrackedApplication(bundleID: id, name: name))
        }
        trackedApps.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        // Adding an app enables the rule. Turn off pauses it without losing the list.
        change { state, _ in state.appWakeEnabled = !trackedApps.isEmpty }
        appsChanged()
        rebuildAppMenu()
    }

    @objc private func removeApp(_ sender: NSButton) {
        guard let id = sender.identifier?.rawValue else { return }
        trackedApps.removeAll { $0.bundleID == id }
        appsChanged()
        save()
        rebuildAppMenu()
    }

    private func rebuildAppMenu() {
        appMenu.removeAllItems()
        let enabled = addItem("Enable app-based wake", action: #selector(toggleAppWake), to: appMenu)
        enabled.state = activity.appWakeEnabled ? .on : .off
        addItem("Choose apps…", action: #selector(chooseApps), to: appMenu)
        appMenuSnapshot = currentAppMenuSnapshot
        if !trackedApps.isEmpty { appMenu.addItem(.separator()) }
        for app in trackedApps {
            let row = NSView(frame: NSRect(x: 0, y: 0, width: 280, height: 28))
            let icon = NSImageView(frame: NSRect(x: 20, y: 6, width: 16, height: 16))
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleID) {
                icon.image = NSWorkspace.shared.icon(forFile: url.path)
            } else {
                icon.image = NSImage(named: NSImage.applicationIconName)
            }
            icon.imageScaling = .scaleProportionallyUpOrDown
            row.addSubview(icon)
            let running = runningAppIDs.contains(app.bundleID)
            let label = NSTextField(labelWithString: app.name + (running ? " (open)" : ""))
            label.frame = NSRect(x: 44, y: 5, width: 198, height: 18)
            label.lineBreakMode = .byTruncatingTail
            row.addSubview(label)
            let remove = NSButton(title: "×", target: self, action: #selector(removeApp(_:)))
            remove.frame = NSRect(x: 248, y: 2, width: 26, height: 24)
            remove.isBordered = false
            remove.font = .systemFont(ofSize: 18)
            remove.identifier = NSUserInterfaceItemIdentifier(app.bundleID)
            remove.toolTip = "Remove \(app.name)"
            remove.setAccessibilityLabel("Remove \(app.name)")
            row.addSubview(remove)
            let item = NSMenuItem(title: app.name, action: nil, keyEquivalent: "")
            item.view = row
            appMenu.addItem(item)
        }
    }

    @objc private func appsChanged() {
        let now = Date()
        activity.advance(now: now)
        updateRunningApps()
        processError = nil
        reconcile(now: now)
        save()
    }

    private func updateRunningApps() {
        let ids = Set(NSWorkspace.shared.runningApplications.filter { !$0.isTerminated }.compactMap(\.bundleIdentifier))
        runningAppIDs = ids
        activity.runningApps = trackedApps.filter { ids.contains($0.bundleID) }.map(\.name)
    }

    @objc private func willSleep() {
        tick()
        activity.setAwake(false, now: Date())
        sleeping = true
        save()
    }

    @objc private func didWake() {
        sleeping = false
        activity.setAwake(false, now: Date())
        updateRunningApps()
        tick()
    }

    private func reconcile(now: Date) {
        if activity.wantsAwake {
            if caffeinateProcess == nil || activeMode != selectedMode {
                stopProcess()
                if processError == nil { startProcess() }
            }
        } else { stopProcess() }
        activity.setAwake(caffeinateProcess?.isRunning == true && !sleeping, now: now)
        updateAppearance()
    }

    private func startProcess() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/caffeinate")
        // The parent PID also releases assertions if this app crashes or is killed.
        process.arguments = selectedMode.arguments + ["-w", String(ProcessInfo.processInfo.processIdentifier)]
        process.terminationHandler = { [weak self] finished in
            DispatchQueue.main.async { [weak self] in
                guard let self, self.caffeinateProcess === finished else { return }
                let now = Date()
                self.activity.advance(now: now)
                self.caffeinateProcess = nil
                self.activeMode = nil
                self.activity.setAwake(false, now: now)
                self.processError = "Caffeinate stopped unexpectedly. Choose a mode to retry."
                self.save()
                self.updateAppearance()
            }
        }
        do {
            try process.run()
            caffeinateProcess = process
            activeMode = selectedMode
        } catch { processError = "Could not start Caffeinate: \(error.localizedDescription)" }
    }

    private func stopProcess() {
        let process = caffeinateProcess
        caffeinateProcess = nil
        activeMode = nil
        if process?.isRunning == true { process?.terminate() }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(activity.stats) { defaults.set(data, forKey: "dailyStats") }
        if let data = try? JSONEncoder().encode(trackedApps) { defaults.set(data, forKey: "trackedApps") }
        defaults.set(activity.appWakeEnabled, forKey: "appWakeEnabled")
    }

    private func updateAppearance() {
        if appMenuSnapshot != currentAppMenuSnapshot { rebuildAppMenu() }
        let isActive = caffeinateProcess?.isRunning == true
        appsItem.state = activity.appWakeEnabled ? .on : .off
        stopAfterItem.state = selectedDuration.seconds == 0 ? .off : .on
        stopAfterItem.title = "Stop after: \(selectedDuration.title.lowercased())"
        let custom = TimerPreset(rawValue: selectedDuration.seconds) == nil
        customDurationItem.state = custom ? .on : .off
        customDurationItem.title = custom ? "Custom: \(selectedDuration.seconds / 60) minutes…" : "Custom…"
        let loginStatus = SMAppService.mainApp.status
        loginItem.state = loginStatus == .enabled ? .on : (loginStatus == .requiresApproval ? .mixed : .off)
        loginItem.title = loginStatus == .requiresApproval ? "Launch at login (approval needed)" : "Launch at login"
        loginSettingsItem.isHidden = loginStatus != .requiresApproval
        var countdown = ""
        if isActive, activity.manualActive, let deadline = activity.manualDeadline {
            let seconds = max(0, Int(ceil(deadline.timeIntervalSinceNow)))
            countdown = String(format: "%d:%02d", seconds / 60, seconds % 60)
        }
        var sources: [String] = []
        if activity.manualActive {
            sources.append(countdown.isEmpty ? "Manual wake" : "Timed wake · \(countdown) left")
        }
        if activity.appWakeEnabled && !activity.runningApps.isEmpty {
            sources.append("Awake via \(activity.runningApps.joined(separator: ", "))")
        }
        var status = "Caffeinate is off"
        if isActive { status = sources.joined(separator: " • ") }
        else if activity.appWakeEnabled { status = "Waiting for selected apps" }
        if let processError { status = processError }
        statusItem.length = countdown.isEmpty ? NSStatusItem.squareLength : NSStatusItem.variableLength
        statusItem.button?.title = countdown.isEmpty ? "" : " \(countdown)"
        statusItem.button?.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        for (timer, item) in timerItems { item.state = selectedDuration.seconds == timer.rawValue ? .on : .off }
        statusItem.button?.image = mugImage(filled: isActive, steam: isActive)
        statusItem.button?.toolTip = "\(status). Click to toggle; right-click for options."
        statusItem.button?.setAccessibilityLabel(status)
        stateItem.title = status
        toggleItem.title = activity.hasSession || isActive ? "Turn off all wake sessions" : "Turn on"
        for (mode, item) in modeItems { item.state = selectedMode == mode ? .on : .off }
        let stats = activity.today(now: Date())
        let minutes = Int(stats.awakeSeconds / 60)
        awakeStatsItem.title = "Awake: \(minutes / 60)h \(minutes % 60)m"
    }

    private func mugImage(filled: Bool, steam: Bool) -> NSImage {
        let image = NSImage(size: NSSize(width: 22, height: 22), flipped: false) { _ in
            NSColor.black.setStroke()
            NSColor.black.setFill()

            let cup = NSBezierPath()
            cup.move(to: NSPoint(x: 3.5, y: 14.5))
            cup.line(to: NSPoint(x: 14.5, y: 14.5))
            cup.line(to: NSPoint(x: 13.4, y: 6.5))
            cup.curve(to: NSPoint(x: 11.4, y: 4.8), controlPoint1: NSPoint(x: 13.2, y: 5.3), controlPoint2: NSPoint(x: 12.5, y: 4.8))
            cup.line(to: NSPoint(x: 6.6, y: 4.8))
            cup.curve(to: NSPoint(x: 4.6, y: 6.5), controlPoint1: NSPoint(x: 5.5, y: 4.8), controlPoint2: NSPoint(x: 4.8, y: 5.3))
            cup.close()
            cup.lineWidth = 1.5
            cup.lineJoinStyle = .round
            if filled { cup.fill() } else { cup.stroke() }

            let handle = NSBezierPath()
            handle.move(to: NSPoint(x: 14.6, y: 12.9))
            handle.curve(to: NSPoint(x: 14.2, y: 7.1), controlPoint1: NSPoint(x: 20.4, y: 14.1), controlPoint2: NSPoint(x: 20.3, y: 7.5))
            handle.lineWidth = 1.5
            handle.lineCapStyle = .round
            handle.stroke()

            let saucer = NSBezierPath()
            saucer.move(to: NSPoint(x: 4.3, y: 2.8))
            saucer.line(to: NSPoint(x: 15.2, y: 2.8))
            saucer.lineWidth = 1.5
            saucer.lineCapStyle = .round
            saucer.stroke()

            if steam {
                for x in [7.5, 11.5] {
                    let steam = NSBezierPath()
                    steam.move(to: NSPoint(x: x, y: 16.5))
                    steam.curve(to: NSPoint(x: x + 0.4, y: 20.5), controlPoint1: NSPoint(x: x - 2, y: 18), controlPoint2: NSPoint(x: x + 2, y: 19))
                    steam.lineWidth = 1.25
                    steam.lineCapStyle = .round
                    steam.stroke()
                }
            }

            return true
        }
        image.isTemplate = true
        return image
    }

    @objc private func quit() { NSApp.terminate(nil) }
}

@main
enum AppMain {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = CaffeinateApp()
        app.delegate = delegate
        app.run()
    }
}
