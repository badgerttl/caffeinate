import Foundation

struct WakeDuration: Equatable {
    static let maximumMinutes = 7 * 24 * 60
    let seconds: Int

    init(seconds: Int) {
        self.seconds = seconds >= 0 && seconds <= Self.maximumMinutes * 60 && seconds % 60 == 0 ? seconds : 0
    }

    init?(minutesText: String) {
        guard let minutes = Int(minutesText.trimmingCharacters(in: .whitespacesAndNewlines)),
              (1...Self.maximumMinutes).contains(minutes) else { return nil }
        seconds = minutes * 60
    }

    var title: String {
        switch seconds {
        case 0: "Until turned off"
        case 3600: "1 hour"
        case 7200: "2 hours"
        default: "\(seconds / 60) minutes"
        }
    }
}

struct DailyStats: Codable {
    var awakeSeconds: TimeInterval = 0
}

/// Tracks wake requests and daily awake time independently of the menu bar UI.
struct ActivityState {
    var manualActive = false
    private(set) var manualDeadline: Date?
    var appWakeEnabled = false {
        didSet { releaseIndefiniteManualWake() }
    }
    var runningApps: [String] = [] {
        didSet { releaseIndefiniteManualWake() }
    }
    private(set) var stats: [String: DailyStats]
    private(set) var isAwake = false
    private var lastSample: Date
    let calendar: Calendar

    init(now: Date, stats: [String: DailyStats] = [:], calendar: Calendar = .current) {
        lastSample = now
        self.stats = stats
        self.calendar = calendar
    }

    var wantsAwake: Bool {
        manualActive || (appWakeEnabled && !runningApps.isEmpty)
    }

    var hasSession: Bool { manualActive || appWakeEnabled }

    mutating func startManual(seconds: Int = 0, now: Date = Date()) {
        manualActive = true
        manualDeadline = seconds > 0 ? now.addingTimeInterval(TimeInterval(seconds)) : nil
        releaseIndefiniteManualWake()
    }

    private mutating func releaseIndefiniteManualWake() {
        if appWakeEnabled, !runningApps.isEmpty, manualDeadline == nil {
            manualActive = false
        }
    }

    mutating func stopAll() {
        manualActive = false
        manualDeadline = nil
        appWakeEnabled = false
    }

    mutating func setAwake(_ awake: Bool, now: Date) {
        // Call advance before changing requests or the process state.
        isAwake = awake
        lastSample = now
    }

    mutating func advance(now: Date) {
        if now > lastSample, isAwake {
            let endOfWake = manualActive && !(appWakeEnabled && !runningApps.isEmpty)
                ? min(now, manualDeadline ?? now) : now
            var cursor = lastSample
            while cursor < endOfWake {
                let nextDay = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: cursor))!
                let end = min(endOfWake, nextDay)
                stats[dayKey(cursor), default: DailyStats()].awakeSeconds += end.timeIntervalSince(cursor)
                cursor = end
            }
        }
        lastSample = now
        if manualActive, let deadline = manualDeadline, now >= deadline {
            manualActive = false
            manualDeadline = nil
        }
    }

    func today(now: Date) -> DailyStats { stats[dayKey(now)] ?? DailyStats() }

    private func dayKey(_ date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }
}
