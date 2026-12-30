import Foundation
import WidgetKit

/// Hands the shown rides to the widgets, through the shared App Group.
enum WidgetBridge {
    private static var order = 0

    static func update(rides: [Ride], goal: Int) {
        order += 1
        let order = order
        Task { await write(rides, goal: goal, order: order) }
    }

    /// Off the main thread: a long history takes a moment to boil down.
    @concurrent
    private static func write(_ rides: [Ride], goal: Int, order: Int) async {
        await WidgetWriter.shared.write(data(rides, goal: goal), order: order)
    }

    nonisolated static func data(_ rides: [Ride], goal: Int) -> WidgetData {
        let list = Selectors.newestFirst(rides).map { r in
            WidgetRide(
                id: r.id, date: Stats.rideDate(r), zone: Stats.rideCalendar(r).timeZone.identifier,
                miles: Stats.rideMiles(r)?.miles, minutes: Stats.rideMinutes(r)?.minutes,
                cents: r.amountCents.map { max(0, $0) } ?? (ZooxFare.isFree(r) ? 0 : nil),
                from: Stats.placeLabel(r.pickup), to: Stats.placeLabel(r.dropoff),
                placeKeys: [Stats.placeKey(r.pickup), Stats.placeKey(r.dropoff)].compactMap { $0 },
                vehicle: r.plate ?? r.vehicleName
            )
        }
        return WidgetData(rides: list, monthlyGoal: goal, updatedAt: Date())
    }
}

private actor WidgetWriter {
    static let shared = WidgetWriter()
    private var lastOrder = -1

    /// A write that arrives after a newer one is dropped.
    func write(_ data: WidgetData, order: Int) {
        guard order > lastOrder else { return }
        lastOrder = order
        do {
            try data.save()
            // The first widget kept its totals here.
            UserDefaults(suiteName: WidgetData.groupId)?.removeObject(forKey: "widget.snapshot.v1")
            WidgetCenter.shared.reloadAllTimelines()
            print("[Widget] saved \(data.rides.count) rides")
        } catch {
            print("[Widget] save failed: \(error)")
        }
    }
}
