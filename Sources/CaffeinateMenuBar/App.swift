import AppKit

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

@MainActor
final class CaffeinateApp: NSObject, NSApplicationDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var caffeinateProcess: Process?
    private var activeMode: WakeMode?
    private var endTime: Date?
    private var selectedMode = WakeMode(rawValue: UserDefaults.standard.string(forKey: "selectedMode") ?? "") ?? .mac
    private var selectedTimer = TimerPreset(rawValue: UserDefaults.standard.integer(forKey: "selectedTimer")) ?? .untilTurnedOff
    private let menu = NSMenu()
    private let toggleItem = NSMenuItem(title: "Start Caffeinate", action: #selector(toggle), keyEquivalent: "")
    private let stateItem = NSMenuItem(title: "Caffeinate is off", action: nil, keyEquivalent: "")
    private var modeItems: [WakeMode: NSMenuItem] = [:]
    private var timerItems: [TimerPreset: NSMenuItem] = [:]

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        guard let button = statusItem.button else { return }
        button.target = self
        button.action = #selector(statusItemClicked)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])

        stateItem.isEnabled = false
        toggleItem.target = self
        menu.addItem(stateItem)
        menu.addItem(toggleItem)
        menu.addItem(.separator())

        for mode in WakeMode.allCases {
            let item = NSMenuItem(title: mode.title, action: #selector(selectMode(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = mode.rawValue
            menu.addItem(item)
            modeItems[mode] = item
        }

        let timerMenu = NSMenu()
        for timer in TimerPreset.allCases {
            let item = NSMenuItem(title: timer.title, action: #selector(selectTimer(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = timer.rawValue
            timerMenu.addItem(item)
            timerItems[timer] = item
        }
        let timerItem = NSMenuItem(title: "Stop after", action: nil, keyEquivalent: "")
        timerItem.submenu = timerMenu
        menu.addItem(timerItem)

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Caffeinate", action: #selector(quit), keyEquivalent: ""))
        menu.items.last?.target = self

        updateAppearance()
    }

    func applicationWillTerminate(_ notification: Notification) {
        stopCaffeinate()
    }

    @objc private func statusItemClicked() {
        if NSApp.currentEvent?.type == .rightMouseUp {
            menu.popUp(positioning: nil, at: .zero, in: statusItem.button)
        } else {
            toggle()
        }
    }

    @objc private func toggle() {
        if caffeinateProcess != nil {
            stopCaffeinate()
        } else {
            startCaffeinate(mode: selectedMode)
        }
        updateAppearance()
    }

    @objc private func selectMode(_ sender: NSMenuItem) {
        guard let rawValue = sender.representedObject as? String,
              let mode = WakeMode(rawValue: rawValue) else { return }
        selectedMode = mode
        UserDefaults.standard.set(mode.rawValue, forKey: "selectedMode")
        startCaffeinate(mode: mode)
        updateAppearance()
    }

    @objc private func selectTimer(_ sender: NSMenuItem) {
        guard let seconds = sender.representedObject as? Int,
              let timer = TimerPreset(rawValue: seconds) else { return }
        selectedTimer = timer
        UserDefaults.standard.set(timer.rawValue, forKey: "selectedTimer")
        if let activeMode {
            startCaffeinate(mode: activeMode)
        }
        updateAppearance()
    }

    private func startCaffeinate(mode: WakeMode) {
        stopCaffeinate()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/caffeinate")
        process.arguments = mode.arguments + (selectedTimer.rawValue == 0 ? [] : ["-t", String(selectedTimer.rawValue)])
        process.terminationHandler = { [weak self] finishedProcess in
            DispatchQueue.main.async { [weak self] in
                guard let self, self.caffeinateProcess === finishedProcess else { return }
                self.caffeinateProcess = nil
                self.activeMode = nil
                self.endTime = nil
                self.updateAppearance()
            }
        }

        do {
            try process.run()
            caffeinateProcess = process
            activeMode = mode
            endTime = selectedTimer.rawValue == 0 ? nil : Date(timeIntervalSinceNow: TimeInterval(selectedTimer.rawValue))
        } catch {
            let alert = NSAlert()
            alert.messageText = "Could not start Caffeinate"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    private func stopCaffeinate() {
        let process = caffeinateProcess
        caffeinateProcess = nil
        activeMode = nil
        endTime = nil
        if process?.isRunning == true {
            process?.terminate()
        }
    }

    private func updateAppearance() {
        let isActive = activeMode != nil
        statusItem.button?.image = mugImage(filled: isActive, steam: isActive)
        let status = activeMode?.title ?? "Caffeinate is off"
        let statusWithTimer = endTime.map {
            "\(status) until \(DateFormatter.localizedString(from: $0, dateStyle: .none, timeStyle: .short))"
        } ?? status
        statusItem.button?.toolTip = "\(statusWithTimer). Click to toggle; right-click for options."
        statusItem.button?.setAccessibilityLabel(statusWithTimer)
        stateItem.title = statusWithTimer
        toggleItem.title = isActive ? "Turn off" : "Turn on"
        for (mode, item) in modeItems {
            item.state = selectedMode == mode ? .on : .off
        }
        for (timer, item) in timerItems {
            item.state = selectedTimer == timer ? .on : .off
        }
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

    @objc private func quit() {
        NSApp.terminate(nil)
    }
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
