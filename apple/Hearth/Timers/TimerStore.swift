import Foundation
import Observation
import UserNotifications

/// Owns every kitchen timer on this device. Each running timer has a matching
/// local notification scheduled for its end time, so it alerts even when the
/// app is in the background or closed.
@Observable
final class TimerStore {
    private static let storageKey = "kitchenTimers"
    /// Finished timers older than this are dropped on launch.
    private static let doneGrace: TimeInterval = 60 * 60

    private(set) var timers: [KitchenTimer] = []
    private(set) var notificationsDenied = false

    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private let center = UNUserNotificationCenter.current()

    init() {
        restore()
        startTickerIfNeeded()
    }

    var hasTimers: Bool { !timers.isEmpty }

    /// The live timer started from a given step, if any (for chips in cook mode).
    func timer(recipeEid: String, stepKey: String) -> KitchenTimer? {
        timers.last { $0.recipeEid == recipeEid && $0.stepKey == stepKey && $0.status != .done }
    }

    // MARK: - Actions

    func start(label: String, seconds: Int, stepKey: String, recipeEid: String, recipeTitle: String) {
        guard seconds > 0 else { return }
        let duration = TimeInterval(seconds)
        let timer = KitchenTimer(
            id: UUID(), label: label, stepKey: stepKey, recipeEid: recipeEid, recipeTitle: recipeTitle,
            duration: duration, status: .running, endsAt: .now.addingTimeInterval(duration),
            remainingWhenPaused: duration
        )
        timers.append(timer)
        changed()
        Task {
            await requestAuthorizationIfNeeded()
            schedule(timer)
        }
    }

    func pause(_ id: UUID) {
        update(id) { t in
            guard t.status == .running else { return }
            t.remainingWhenPaused = t.remaining(at: .now)
            t.status = .paused
            t.endsAt = nil
        }
        unschedule(id)
    }

    func resume(_ id: UUID) {
        update(id) { t in
            guard t.status == .paused else { return }
            t.status = .running
            t.endsAt = .now.addingTimeInterval(t.remainingWhenPaused)
        }
        if let t = timers.first(where: { $0.id == id }) { schedule(t) }
    }

    func restart(_ id: UUID) {
        update(id) { t in
            t.status = .running
            t.endsAt = .now.addingTimeInterval(t.duration)
            t.remainingWhenPaused = t.duration
        }
        if let t = timers.first(where: { $0.id == id }) { schedule(t) }
    }

    /// Stop and remove a timer (cancel while running, dismiss once done).
    func remove(_ id: UUID) {
        timers.removeAll { $0.id == id }
        unschedule(id)
        changed()
    }

    func clearDone() {
        timers.removeAll { $0.status == .done }
        changed()
    }

    // MARK: - Internals

    private func update(_ id: UUID, _ body: (inout KitchenTimer) -> Void) {
        guard let i = timers.firstIndex(where: { $0.id == id }) else { return }
        body(&timers[i])
        changed()
    }

    private func changed() {
        persist()
        startTickerIfNeeded()
    }

    /// Flip expired timers to done. The notification itself is the alert.
    private func tick() {
        let now = Date.now
        var any = false
        for i in timers.indices where timers[i].isExpired(at: now) {
            timers[i].status = .done
            any = true
        }
        if any { persist() }
    }

    private func startTickerIfNeeded() {
        guard ticker == nil, timers.contains(where: { $0.status == .running }) else { return }
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                guard let self else { return }
                self.tick()
                if !self.timers.contains(where: { $0.status == .running }) {
                    self.ticker = nil
                    return
                }
            }
        }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(timers) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }

    private func restore() {
        guard let data = UserDefaults.standard.data(forKey: Self.storageKey),
              let saved = try? JSONDecoder().decode([KitchenTimer].self, from: data) else { return }
        let now = Date.now
        timers = saved.compactMap { t in
            var t = t
            if t.isExpired(at: now) { t.status = .done }
            if t.status == .done, now.timeIntervalSince(t.endsAt ?? now) > Self.doneGrace { return nil }
            return t
        }
        persist()
    }

    // MARK: - Notifications

    private func requestAuthorizationIfNeeded() async {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined:
            let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            notificationsDenied = !granted
        case .denied:
            notificationsDenied = true
        default:
            notificationsDenied = false
        }
    }

    private func schedule(_ timer: KitchenTimer) {
        guard timer.status == .running, let endsAt = timer.endsAt else { return }
        let content = UNMutableNotificationContent()
        content.title = "⏱ \(timer.label) is done"
        content.body = timer.recipeTitle
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        content.threadIdentifier = timer.recipeEid
        content.userInfo = ["recipeEid": timer.recipeEid]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, endsAt.timeIntervalSinceNow), repeats: false)
        center.add(UNNotificationRequest(identifier: timer.id.uuidString, content: content, trigger: trigger))
    }

    private func unschedule(_ id: UUID) {
        center.removePendingNotificationRequests(withIdentifiers: [id.uuidString])
        center.removeDeliveredNotifications(withIdentifiers: [id.uuidString])
    }
}

/// Shows timer alerts as banners with sound even while Hearth is in front.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }
}
