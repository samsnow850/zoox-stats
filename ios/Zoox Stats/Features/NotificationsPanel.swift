import SwiftUI
import UIKit
import UserNotifications

/// Settings section: ride notifications on/off, the current "Road to" target, and a sample.
struct NotificationsPanel: View {
    @Environment(RideStore.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(Notifier.enabledKey) private var enabled = true
    @State private var status: UNAuthorizationStatus = .notDetermined
    @State private var sent = false

    var body: some View {
        let road = RideCoach.road(store.allRides.count)
        Panel(title: "Notifications", footer: footer) {
            HStack(spacing: 14) {
                IconChip(symbol: "bell.badge.fill", tint: Palette.danger)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Ride notifications").font(AppFont.zoox(17, relativeTo: .body))
                    Text("New rides, milestones and big weeks").font(AppFont.zoox(13.5, relativeTo: .footnote)).foregroundStyle(Palette.zooxDim)
                }
                Spacer(minLength: 8)
                Toggle("Ride notifications", isOn: $enabled)
                    .labelsHidden()
                    .tint(Palette.accent)
                    .accessibilityIdentifier("notifications-toggle")
            }

            if status == .denied && enabled {
                ActionRow(action: openSystemSettings) {
                    InfoRow(symbol: "exclamationmark.triangle.fill", tint: Palette.time, title: "Turned off in iPhone Settings", subtitle: "Tap to allow notifications")
                }
            }

            if !store.allRides.isEmpty {
                InfoRow(
                    symbol: "flag.checkered", tint: Palette.distance,
                    title: "Road to \(Fmt.int(road.target))",
                    subtitle: "\(road.left) \(road.left == 1 ? "ride" : "rides") to go · \(road.percent)% there"
                )
                if enabled {
                    ActionRow(showsChevron: false, action: sendSample) {
                        InfoRow(symbol: sent ? "checkmark.circle.fill" : "paperplane.fill", tint: Palette.accent, title: sent ? "Sent" : "Send a sample notification")
                    }
                    .accessibilityIdentifier("notifications-sample")
                }
            }
        }
        .task { await refresh() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await refresh() } } }
        .onChange(of: enabled) { _, on in
            Task {
                if on {
                    await Notifier.shared.requestIfNeeded()
                    await Notifier.shared.scheduleNudge(rides: store.allRides)
                } else {
                    Notifier.shared.cancelAll()
                }
                await refresh()
            }
        }
    }

    private var footer: String {
        "Once a sync finishes you get one note with your new rides and real totals, a cheer at every milestone, "
            + "and a nudge if a few days pass without a ride. Your goal is 100 rides, then each next hundred."
    }

    private func refresh() async {
        status = await Notifier.shared.authorizationStatus()
    }

    private func sendSample() {
        Task {
            let ok = await Notifier.shared.sendPreview(rides: store.allRides)
            await refresh()
            guard ok else { return }
            Haptic.tick()
            withAnimation(.snappy) { sent = true }
            try? await Task.sleep(for: .seconds(2.5))
            withAnimation(.snappy) { sent = false }
        }
    }

    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openNotificationSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}
