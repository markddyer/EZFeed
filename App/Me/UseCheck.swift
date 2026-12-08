import Foundation

/// E57, ENG-T21: the early use check after build step 2. Me shows the logged days and the median seconds per log;
/// the result goes to the owner before step 5.
///
/// How a log is timed (build choice): from opening Type it to "Log it"; for a one-tap log (the card, Recent, Same as
/// yesterday), from the moment the app came to the front, if that was under 10 minutes ago. Other logs are not timed.
enum UseCheck {
    static let oneTapWindow: TimeInterval = 10 * 60

    /// The median of the timed logs, or nil when none are timed.
    static func median(_ seconds: [Double]) -> Double? {
        let timed = seconds.filter { $0 >= 0 }.sorted()
        guard !timed.isEmpty else { return nil }
        let middle = timed.count / 2
        return timed.count % 2 == 1 ? timed[middle] : (timed[middle - 1] + timed[middle]) / 2
    }

    /// Seconds for a one-tap log, or nil when the app came to the front too long ago to count.
    static func oneTapSeconds(activeSince: Date?, now: Date) -> Double? {
        guard let activeSince else { return nil }
        let seconds = now.timeIntervalSince(activeSince)
        return (0...oneTapWindow).contains(seconds) ? seconds : nil
    }

    /// "Median log: 7 s".
    static func line(_ median: Double?) -> String? {
        median.map { "Median log: \(Int($0.rounded())) s" }
    }
}
