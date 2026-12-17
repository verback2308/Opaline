import Foundation

/// Times one main-thread step and logs how long it took.
///
/// Shares the Main Thread Watchdog's switch
/// (`UserDefaultsKeys.Debug.mainThreadWatchdog`): the watchdog reports *that*
/// the main thread stalled, this reports *which step* was running. With the
/// switch off a call costs one `UserDefaults` read plus the closure — no
/// clock reads, no logging, nothing kept.
///
/// The flag is read per call rather than cached, because the settings toggle
/// starts and stops the watchdog live and tracing has to follow it.
///
/// Every line carries the label's running total for the session, so the steps
/// can be ranked by reading the last line of each label instead of adding up
/// dozens of entries by hand. That ranking is the point: absolute numbers
/// differ hugely between a simulator and an iPad mini 2, the order does not.
enum PerfTrace {
    private struct Tally {
        var count = 0
        var totalMs: Double = 0
    }

    /// Unsynchronised on purpose: every traced step is main-thread UI work,
    /// which is the only thing this is meant to measure.
    private static var tallies: [String: Tally] = [:]

    static var isEnabled: Bool {
        UserDefaults.standard.bool(
            forKey: UserDefaultsKeys.Debug.mainThreadWatchdog
        )
    }

    @discardableResult
    static func measure<T>(_ label: String, _ body: () -> T) -> T {
        guard isEnabled else {
            return body()
        }
        let start = CFAbsoluteTimeGetCurrent()
        let result = body()
        record(label, ms: (CFAbsoluteTimeGetCurrent() - start) * 1_000)
        return result
    }

    /// Drops the running totals, so the next video's numbers are its own.
    static func resetTallies() {
        tallies.removeAll()
    }

    private static func record(_ label: String, ms: Double) {
        var tally = tallies[label] ?? Tally()
        tally.count += 1
        tally.totalMs += ms
        tallies[label] = tally
        AppLog.perf(
            String(
                format: "%@ %.1fms (total %.1fms over %d)",
                label,
                ms,
                tally.totalMs,
                tally.count
            )
        )
    }
}
