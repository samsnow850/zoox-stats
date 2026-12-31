import SwiftUI

struct RideCardDraft: Equatable {
    var showDate = true
    var showPlate = true
    var showMap: Bool

    init(ride: Ride) {
        showMap = ride.hasMapData
    }
}

struct RideCardEditor: View {
    let ride: Ride
    @Environment(\.dismiss) private var dismiss
    @AppStorage("rideCard.dark") private var dark = true
    @State private var draft: RideCardDraft
    @State private var snapshot: RideCardRenderer.Snap?
    @State private var loading = false
    @State private var image: UIImage?

    init(ride: Ride) {
        self.ride = ride
        _draft = State(initialValue: RideCardDraft(ride: ride))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Picker("Card appearance", selection: $dark) {
                        Text("Light").tag(false)
                        Text("Dark").tag(true)
                    }
                    .pickerStyle(.segmented)

                    if loading {
                        ProgressView("Preparing route…").frame(height: 390)
                    } else if let image {
                        RideCardActions(image: image)
                    } else {
                        Text("Unable to render this card.").foregroundStyle(.secondary)
                    }

                    if draft.showMap && !loading && snapshot == nil {
                        Text("Route unavailable. The card will use a vehicle illustration.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }

                    if ride.hasMapData || Stats.rideDate(ride) != nil || ride.displayPlate != nil {
                        VStack(spacing: 14) {
                            if ride.hasMapData {
                                Toggle("Route diagram", isOn: $draft.showMap)
                            }
                            if Stats.rideDate(ride) != nil {
                                if ride.hasMapData { Divider() }
                                Toggle("Date and time", isOn: $draft.showDate)
                            }
                            if ride.displayPlate != nil {
                                if ride.hasMapData || Stats.rideDate(ride) != nil { Divider() }
                                Toggle("License plate", isOn: $draft.showPlate)
                            }
                        }
                        .padding(18).cardSurface(radius: 20)
                    }
                }
                .frame(maxWidth: 480)
                .padding(20)
                .frame(maxWidth: .infinity)
            }
            .navigationTitle("Ride card")
            .navigationBarTitleDisplayMode(.inline)
            .background(Palette.canvas.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                }
            }
        }
        .task(id: draft.showMap ? dark : nil) {
            loading = draft.showMap
            let result = draft.showMap ? await RideCardRenderer.snapshot(ride, dark: dark) : nil
            guard !Task.isCancelled else { return }
            snapshot = result
            loading = false
            render()
        }
        .onChange(of: draft) { old, new in
            if old.showMap == new.showMap { render() }
        }
        .onChange(of: dark) { if !draft.showMap { render() } }
    }

    private func render() {
        guard !loading else { return }
        image = RideCardRenderer.render(ride, snap: snapshot, draft: draft, dark: dark)
    }
}
