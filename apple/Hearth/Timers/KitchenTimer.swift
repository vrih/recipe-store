import Foundation

/// A running, paused or finished kitchen timer. Like the web app, timers live
/// on the device; they use an absolute end time so they never drift.
struct KitchenTimer: Codable, Identifiable, Hashable {
    enum Status: String, Codable { case running, paused, done }

    let id: UUID
    var label: String
    /// The step it was started from (`step key`, `fav:<id>` or `custom`).
    let stepKey: String
    let recipeEid: String
    let recipeTitle: String
    let duration: TimeInterval
    var status: Status
    /// Completion time while running; the finish moment once done.
    var endsAt: Date?
    /// Authoritative time left while paused.
    var remainingWhenPaused: TimeInterval

    func remaining(at now: Date) -> TimeInterval {
        switch status {
        case .running: max(0, (endsAt ?? now).timeIntervalSince(now))
        case .paused: max(0, remainingWhenPaused)
        case .done: 0
        }
    }

    func isExpired(at now: Date) -> Bool {
        status == .running && (endsAt.map { $0 <= now } ?? false)
    }
}

enum Durations {
    /// "1 hr 5 min", "10 min", "45 sec" — matches the web app's labels.
    static func label(_ seconds: Int) -> String {
        let h = seconds / 3600, m = (seconds % 3600) / 60, s = seconds % 60
        var parts: [String] = []
        if h > 0 { parts.append("\(h) hr") }
        if m > 0 { parts.append("\(m) min") }
        if s > 0 && h == 0 { parts.append("\(s) sec") }
        return parts.isEmpty ? "0 sec" : parts.joined(separator: " ")
    }

    /// Countdown clock: "09:59" or "1:02:03".
    static func clock(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval.rounded(.up)))
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0
            ? String(format: "%d:%02d:%02d", h, m, s)
            : String(format: "%02d:%02d", m, s)
    }
}
