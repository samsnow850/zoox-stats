import Foundation
import UIKit
import UserNotifications

/// Local notifications about the rider's progress: new rides after a sync,
/// milestone hits, big weeks, and a "hey" nudge a few days out.
@MainActor
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifier()
    static let enabledKey = "zoox.notify.enabled"

    private let center = UNUserNotificationCenter.current()
    private let nudgeId = "coach.nudge"

    var isEnabled: Bool {
        UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true
    }

    /// Call once at launch so banners also show while the app is open.
    func start() {
        center.delegate = self

        // Retire reminders and push registration from older versions on first launch after upgrade.
        let defaults = UserDefaults.standard
        let migration = "zoox.retiredServiceAlerts"
        guard !defaults.bool(forKey: migration) else { return }
        let reminders = ["sf.open", "sf.close"]
        center.removePendingNotificationRequests(withIdentifiers: reminders)
        center.removeDeliveredNotifications(withIdentifiers: reminders)
        if UIApplication.shared.isRegisteredForRemoteNotifications {
            UIApplication.shared.unregisterForRemoteNotifications()
        }
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("sf.") {
            defaults.removeObject(forKey: key)
        }
        defaults.set(true, forKey: migration)
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    /// Asks for permission the first time; returns whether notifications are allowed.
    @discardableResult
    func requestIfNeeded() async -> Bool {
        guard isEnabled else { return false }
        let status = await authorizationStatus()
        switch status {
        case .authorized, .provisional, .ephemeral: return true
        case .denied: return false
        case .notDetermined:
            do {
                let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
                print("[Notifier] permission \(granted ? "granted" : "declined")")
                return granted
            } catch {
                print("[Notifier] permission request failed: \(error.localizedDescription)")
                return false
            }
        @unknown default: return false
        }
    }

    /// Ride count before the first sync of the current run, while we wait for the run to finish.
    private var pendingBefore: Int?
    private var pendingTask: Task<Void, Never>?
    /// How long syncing must stay quiet before we announce. Opening the app can set off a few
    /// syncs back to back (several accounts, a retry), and they should add up to one message.
    private let settleDelay: Duration = .seconds(4)

    /// After a sync: wait until every sync has finished and the numbers are final, then announce
    /// the new rides once, with the real totals, and refresh the nudge.
    func syncFinished(before: Int, store: RideStore) {
        guard isEnabled else { return }
        if pendingBefore == nil { pendingBefore = before }
        pendingTask?.cancel()
        pendingTask = Task { [weak self, weak store] in
            guard let self else { return }
            // Keep waiting while anything is still syncing.
            repeat {
                try? await Task.sleep(for: self.settleDelay)
                if Task.isCancelled { return }
            } while store?.status.isSyncing == true
            guard let store, let start = self.pendingBefore else { return }
            self.pendingBefore = nil
            await self.announce(before: start, rides: store.allRides)
        }
    }

    private func announce(before: Int, rides: [Ride]) async {
        guard await requestIfNeeded() else { return }
        let now = Date()
        let week = RideCoach.ridesThisWeek(rides, now: now)
        if let message = RideCoach.syncMessage(before: before, after: rides.count, week: week) {
            print("[Notifier] sync run done: \(before) -> \(rides.count) rides, posting \"\(message.title)\"")
            await post(message, id: "coach.sync")
        } else {
            print("[Notifier] sync run done: \(before) -> \(rides.count) rides, nothing new to announce")
        }
        await scheduleNudge(rides: rides, now: now)
    }

    /// Re-plans the "hey" reminder: three days after the latest ride, at 6 pm.
    func scheduleNudge(rides: [Ride], now: Date = Date()) async {
        center.removePendingNotificationRequests(withIdentifiers: [nudgeId])
        guard isEnabled, !rides.isEmpty, await authorizationStatus() == .authorized else { return }
        let cal = Stats.calendar
        let latest = rides.compactMap(Stats.rideDate).max() ?? now
        let base = max(latest, now)
        guard let day = cal.date(byAdding: .day, value: 3, to: base),
              let fire = cal.date(bySettingHour: 18, minute: 0, second: 0, of: day) else { return }
        let message = RideCoach.nudgeMessage(count: rides.count)
        let parts = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        do {
            try await center.add(UNNotificationRequest(identifier: nudgeId, content: content(message), trigger: trigger))
            print("[Notifier] nudge set for \(fire): \"\(message.title)\"")
        } catch {
            print("[Notifier] nudge failed: \(error.localizedDescription)")
        }
    }

    /// Sends the rider's real progress right now, so they can see what a notification looks like.
    func sendPreview(rides: [Ride]) async -> Bool {
        guard await requestIfNeeded() else { return false }
        let week = RideCoach.ridesThisWeek(rides, now: Date())
        await post(RideCoach.statusMessage(count: rides.count, week: week), id: "coach.preview", delay: 1)
        return true
    }

    func cancelAll() {
        center.removePendingNotificationRequests(withIdentifiers: [nudgeId])
        print("[Notifier] reminders cancelled")
    }

    private func content(_ m: RideCoach.Message) -> UNMutableNotificationContent {
        let c = UNMutableNotificationContent()
        c.title = m.title
        c.body = m.body
        c.sound = .default
        c.threadIdentifier = "rides"
        return c
    }

    private func post(_ m: RideCoach.Message, id: String, delay: TimeInterval = 0.5) async {
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
        do {
            try await center.add(UNNotificationRequest(identifier: id, content: content(m), trigger: trigger))
        } catch {
            print("[Notifier] post failed: \(error.localizedDescription)")
        }
    }

    // MARK: UNUserNotificationCenterDelegate

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
