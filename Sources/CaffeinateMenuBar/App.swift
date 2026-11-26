import AppKit

@MainActor
final class CaffeinateApp: NSObject, NSApplicationDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var caffeinateProcess: Process?
    private let menu = NSMenu()
    private let toggleItem = NSMenuItem(title: "Start Caffeinate", action: #selector(toggle), keyEquivalent: "")
    private let stateItem = NSMenuItem(title: "Caffeinate is off", action: nil, keyEquivalent: "")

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
            startCaffeinate()
        }
        updateAppearance()
    }

    private func startCaffeinate() {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/caffeinate")
        process.arguments = ["-di"]
        process.terminationHandler = { [weak self] finishedProcess in
            DispatchQueue.main.async { [weak self] in
                guard let self, self.caffeinateProcess === finishedProcess else { return }
                self.caffeinateProcess = nil
                self.updateAppearance()
            }
        }

        do {
            try process.run()
            caffeinateProcess = process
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
        if process?.isRunning == true {
            process?.terminate()
        }
    }

    private func updateAppearance() {
        let isActive = caffeinateProcess != nil
        statusItem.button?.image = mugImage(filled: isActive)
        statusItem.button?.toolTip = isActive
            ? "Caffeinate is on. Click to turn it off; right-click for options."
            : "Caffeinate is off. Click to turn it on; right-click for options."
        statusItem.button?.setAccessibilityLabel(isActive ? "Caffeinate on" : "Caffeinate off")
        stateItem.title = isActive ? "Caffeinate is on" : "Caffeinate is off"
        toggleItem.title = isActive ? "Stop Caffeinate" : "Start Caffeinate"
    }

    private func mugImage(filled: Bool) -> NSImage {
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

            if filled {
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
