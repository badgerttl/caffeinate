import Foundation

@main
enum ActivityStateTests {
    static func main() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = ISO8601DateFormatter().date(from: "2026-11-26T23:59:50Z")!
        var checks = 0
        func check(_ condition: @autoclosure () -> Bool, _ message: String) {
            precondition(condition(), message)
            checks += 1
        }
        func state() -> ActivityState { ActivityState(now: start, calendar: calendar) }
        func date(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }

        check(WakeDuration(minutesText: " 45 ")?.seconds == 2700, "Custom minutes accept surrounding whitespace")
        for invalid in ["", "0", "-1", "1.5", "abc", "10081", "999999999999999999999999"] {
            check(WakeDuration(minutesText: invalid) == nil, "Reject invalid custom duration: \(invalid)")
        }
        check(WakeDuration(minutesText: "1")?.seconds == 60, "Accept the minimum duration")
        check(WakeDuration(minutesText: "10080")?.seconds == 604800, "Accept the maximum duration")
        check(WakeDuration(seconds: 2700).title == "45 minutes", "Restored custom durations retain their label")
        check(WakeDuration(seconds: 3600).title == "1 hour", "Preset labels remain readable")
        check(WakeDuration(seconds: 0).title == "Until turned off", "Indefinite wake has a clear label")
        check(WakeDuration(seconds: -60).seconds == 0 && WakeDuration(seconds: 61).seconds == 0, "Invalid saved durations reset to indefinite wake")

        var handoff = state()
        handoff.startManual(now: start)
        handoff.appWakeEnabled = true
        handoff.runningApps = ["Herdr"]
        check(!handoff.manualActive && handoff.wantsAwake, "An active app rule takes over indefinite manual wake")
        handoff.runningApps = []
        check(!handoff.wantsAwake, "Manual wake must not remain behind after the app closes")
        handoff.runningApps = ["Herdr"]
        handoff.startManual(now: start)
        check(!handoff.manualActive && handoff.wantsAwake, "Indefinite manual wake yields to an existing app request")
        handoff.startManual(seconds: 60, now: start)
        check(handoff.manualActive && handoff.manualDeadline == date(60), "An explicit timer remains active alongside an app rule")

        var custom = state()
        custom.startManual(seconds: WakeDuration(minutesText: "45")!.seconds, now: start)
        custom.advance(now: date(2699))
        check(custom.manualActive, "Custom wake remains active before its deadline")
        custom.advance(now: date(2700))
        check(!custom.manualActive, "Custom wake expires at its deadline")

        var manual = state()
        manual.startManual()
        manual.setAwake(true, now: start)
        manual.advance(now: date(10000))
        check(manual.manualActive && manual.wantsAwake, "Manual wake stays active until turned off")
        check(manual.today(now: start).awakeSeconds == 10, "Split awake time at midnight")
        check(manual.today(now: date(10000)).awakeSeconds == 9990, "Count the remaining time on the new day")

        var overlap = state()
        overlap.appWakeEnabled = true
        check(overlap.hasSession && !overlap.wantsAwake, "An enabled rule waits for a selected app")
        overlap.runningApps = ["Example"]
        check(overlap.wantsAwake, "An open selected app requests wake")
        overlap.startManual()
        overlap.setAwake(true, now: start)
        overlap.advance(now: date(100))
        check(overlap.today(now: start).awakeSeconds + overlap.today(now: date(100)).awakeSeconds == 100, "Overlapping requests count time once")
        overlap.runningApps = []
        check(!overlap.wantsAwake && !overlap.manualActive, "The app rule replaces indefinite manual wake, so quitting releases wake")
        overlap.manualActive = false
        check(!overlap.wantsAwake, "Quitting the last selected app releases its wake request")
        overlap.runningApps = ["Example"]
        overlap.startManual()
        overlap.stopAll()
        check(!overlap.hasSession && !overlap.wantsAwake, "Turn off stops manual wake and disables app rules")

        var timed = state()
        timed.startManual(seconds: 30, now: start)
        timed.setAwake(true, now: start)
        timed.advance(now: date(60))
        check(!timed.manualActive && !timed.wantsAwake, "A delayed tick expires manual wake")
        check(timed.today(now: start).awakeSeconds == 10 && timed.today(now: date(60)).awakeSeconds == 20, "Do not count awake time beyond the deadline")
        timed.startManual(seconds: 30, now: date(60))
        timed.appWakeEnabled = true
        timed.runningApps = ["Example"]
        timed.setAwake(true, now: date(60))
        timed.advance(now: date(120))
        check(!timed.manualActive && timed.wantsAwake, "Timer expiry preserves an active app wake request")
        check(timed.today(now: date(120)).awakeSeconds == 80, "App wake continues accounting beyond the manual deadline")
        timed.startManual(seconds: 30, now: date(120))
        timed.startManual(seconds: 60, now: date(130))
        timed.advance(now: date(160))
        check(timed.manualActive && timed.manualDeadline == date(190), "Changing the duration restarts the countdown")
        timed.stopAll()
        check(timed.manualDeadline == nil, "Turning off clears the countdown")

        var sleep = state()
        sleep.startManual()
        sleep.setAwake(true, now: start)
        sleep.advance(now: date(100))
        sleep.setAwake(false, now: date(100))
        sleep.advance(now: date(10000))
        check(sleep.today(now: start).awakeSeconds + sleep.today(now: date(10000)).awakeSeconds == 100, "System sleep does not increase awake time")
        sleep.setAwake(true, now: date(10000))
        sleep.advance(now: date(10060))
        check(sleep.today(now: date(10060)).awakeSeconds == 150, "Accounting resumes after sleep")
        let data = try JSONEncoder().encode(sleep.stats)
        let restoredStats = try JSONDecoder().decode([String: DailyStats].self, from: data)
        let restored = ActivityState(now: date(20000), stats: restoredStats, calendar: calendar)
        check(restored.today(now: date(20000)).awakeSeconds == 150, "Awake totals survive relaunch")
        check(!restored.wantsAwake, "Manual wake starts off after relaunch")
        let legacy = Data("{\"2026-11-27\":{\"awakeSeconds\":42,\"breaksTaken\":2,\"coffeesLogged\":1,\"pomodorosCompleted\":3}}".utf8)
        let migrated = try JSONDecoder().decode([String: DailyStats].self, from: legacy)
        check(migrated["2026-11-27"]?.awakeSeconds == 42, "Existing awake totals survive removal of timer counters")
        print("Passed \(checks) activity checks")
    }
}
