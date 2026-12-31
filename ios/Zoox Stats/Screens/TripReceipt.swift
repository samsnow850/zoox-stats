import SwiftUI

struct TripReceiptHeader: View {
    let ride: Ride

    var body: some View {
        let date = Stats.rideDate(ride)
        let miles = Stats.rideMiles(ride)
        let minutes = Stats.rideMinutes(ride)
        VStack(alignment: .leading, spacing: 24) {
            if ride.hasMapData {
                let path = Selectors.displayPath(ride)
                RouteMap(points: path, pickup: ride.pickup.coordinate ?? path.first,
                         dropoff: ride.dropoff.coordinate ?? path.last, height: 246)
                    .padding(.horizontal, -4)
            } else {
                Label("Map unavailable for this trip", systemImage: "map")
                    .font(.zooxSmall).foregroundStyle(Palette.zooxDim)
                    .frame(maxWidth: .infinity, minHeight: 76)
                    .background(Palette.card, in: .rect(cornerRadius: 18))
            }

            VStack(alignment: .leading, spacing: 10) {
                Text(Stats.placeLabel(ride.dropoff))
                    .font(.rider(24)).accessibilityAddTraits(.isHeader)
                Text(date == nil ? "Unknown date" : Stats.localDateTime(ride))
                    .font(.rider(16)).foregroundStyle(Palette.zooxDim)
                if miles != nil || minutes != nil {
                    ZooxTripFacts(
                        miles: miles.map { "\(Fmt.fixed($0.miles, 2)) mi" + ($0.estimated ? " (est.)" : "") },
                        minutes: minutes.map { Fmt.duration($0.minutes) + ($0.estimated ? " (est.)" : "") }
                    )
                }
                if ride.isImported { ImportedBadge() }
            }
        }
    }
}

struct TripReceiptMenu: View {
    let ride: Ride
    @Environment(RideStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var confirmingDelete = false
    @State private var editing = false

    var body: some View {
        Menu {
            Button { editing = true } label: { Label("Ride card", systemImage: "photo") }
            ShareLink(item: shareText) { Label("Share as text", systemImage: "text.quote") }
            Button(role: .destructive) { confirmingDelete = true } label: {
                Label {
                    Text("Delete saved ride")
                } icon: {
                    Image(systemName: "trash")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.red)
                }
            }
            .tint(.red)
            .disabled(store.status.isSyncing)
        } label: {
            Label("Trip actions", systemImage: "line.3.horizontal")
                .labelStyle(.iconOnly)
        }
        .accessibilityHint("Edit a ride card, share details or delete this ride")
        .alert("Delete saved ride?", isPresented: $confirmingDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                do {
                    try store.deleteRide(ride.id)
                    dismiss()
                } catch {
                    router.alert = AlertMessage(title: "Couldn’t delete ride", message: error.localizedDescription)
                }
            }
        } message: {
            Text("This removes the trip and its note from the selected accounts on this device. Syncing or importing again may restore the trip.")
        }
        .sheet(isPresented: $editing) { RideCardEditor(ride: ride) }
    }

    private var shareText: String {
        let distance = Stats.rideMiles(ride).map { Fmt.miles($0.miles) }
        let duration = Stats.rideMinutes(ride).map { Fmt.duration($0.minutes) }
        return [
            "Zoox ride, " + Fmt.dateLong(Stats.localDay(ride)),
            Selectors.rideTitle(ride),
            [distance, duration].compactMap { $0 }.joined(separator: " · ")
        ].filter { !$0.isEmpty }.joined(separator: "\n")
    }
}
