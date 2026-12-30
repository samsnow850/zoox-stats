import SwiftUI

/// Give a place a short name like "Home", so rides read "Home → Work".
struct NicknameSheet: View {
    let key: String
    let address: String
    @Environment(RideStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @FocusState private var focused: Bool

    var body: some View {
        let current = store.nicknames[key]
        BrandSheet(title: current == nil ? "Name this place" : "Rename place", subtitle: address, closeLabel: "Cancel") {
            VStack(alignment: .leading, spacing: 18) {
                TextField("Name, like Home", text: $name)
                    .font(AppFont.title(20))
                    .padding(.horizontal, 18)
                    .frame(height: 60)
                    .background(Palette.card, in: .rect(cornerRadius: 18, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(focused ? Palette.accent.opacity(0.6) : Palette.hairline, lineWidth: 1)
                    }
                    .focused($focused)
                    .submitLabel(.done)
                    .onSubmit(save)
                    .accessibilityIdentifier("nickname-field")
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(PlaceNicknames.suggestions, id: \.self) { s in
                            Button { Haptic.tick(); name = s } label: {
                                Label(s.uppercased(), systemImage: PlaceNicknames.symbol(for: s))
                                    .font(AppFont.title(12))
                                    .padding(.horizontal, 14).padding(.vertical, 10)
                                    .background(name == s ? Palette.accent.opacity(0.2) : Palette.fill, in: .capsule)
                                    .foregroundStyle(name == s ? Palette.accent : .primary)
                            }
                            .buttonStyle(PressScaleStyle())
                        }
                    }
                }
                .scrollIndicators(.hidden)
                Button(action: save) {
                    Text("Save name").frame(maxWidth: .infinity)
                }
                .buttonStyle(.pill)
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                .accessibilityIdentifier("nickname-save")
                if current != nil {
                    Button("Remove name", role: .destructive) {
                        store.setNickname(nil, for: key)
                        dismiss()
                    }
                    .font(AppFont.title(13))
                    .foregroundStyle(Palette.place)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .onAppear {
            name = current ?? ""
            focused = true
        }
    }

    private func save() {
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        store.setNickname(name, for: key)
        Haptic.celebrate()
        dismiss()
    }
}

/// Settings panel listing named places.
struct FavoritePlacesPanel: View {
    @Environment(RideStore.self) private var store

    var body: some View {
        let named = Selectors.aggregatePlaces(store.rides).filter { store.nicknames[$0.key] != nil }
        Panel(
            title: "Favorite places",
            footer: named.isEmpty
                ? "Open any place (from a ride or Top places) and tap Name to call it Home, Work or anything you like. Rides then read \"Home → Work\"."
                : "Rides to and from these places show their names instead of the address."
        ) {
            if named.isEmpty {
                InfoRow(symbol: "star", tint: Palette.time, title: "No named places yet")
            }
            ForEach(named) { p in
                NavRow(route: .place(p.key)) {
                    InfoRow(symbol: PlaceNicknames.symbol(for: p.label), tint: Palette.time, title: p.label, subtitle: p.fullName, value: "\(p.rideIds.count)")
                }
            }
        }
    }
}
