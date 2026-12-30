import SwiftUI

/// One Zoox account: rename, sync, reconnect, sign out or remove.
struct AccountDetailView: View {
    let id: String
    @Environment(RideStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var renaming = false
    @State private var draft = ""
    @State private var confirmDisconnect = false
    @State private var confirmRemove = false

    var body: some View {
        if let account = store.account(id) {
            detail(account)
        } else {
            EmptyStateView(symbol: "person.crop.circle.badge.questionmark", title: "Account not found", message: "It may have been removed.")
                .screenBackground()
                .zooxPage("Account")
        }
    }

    private func detail(_ account: Account) -> some View {
        let connected = store.hasTokens(id)
        let isFile = account.source == .import
        let receipts = account.shownRides.count - account.rides.count
        return ScreenScroll {
            TileGrid {
                StatTile(symbol: "car.fill", tint: Palette.accent, label: "Rides", value: Fmt.int(account.shownRides.count), caption: receipts > 0 ? "\(Fmt.int(receipts)) from receipts" : nil)
                StatTile(
                    symbol: isFile ? "doc.fill" : "person.crop.circle.fill", tint: Palette.money, label: "Status",
                    value: isFile ? "File" : connected ? "Live" : "Off",
                    caption: isFile ? "Imported" : connected ? "Signed in" : "Signed out"
                )
            }
            .environment(\.countSection, "Account")

            Panel(
                title: "Account",
                footer: account.phoneNumber.map { "Zoox phone •••• \($0.suffix(4))" }
            ) {
                ActionRow(action: {
                    draft = account.name
                    renaming = true
                }) {
                    InfoRow(symbol: "pencil", tint: Palette.accent, title: "Name", value: account.name)
                }
                InfoRow(
                    symbol: "clock.arrow.circlepath", tint: Palette.time, title: "Last updated",
                    value: account.syncedAt.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "–"
                )
                ActionRow(showsChevron: false, action: {
                    store.select(id)
                    router.tab = .overview
                    dismiss()
                }) {
                    InfoRow(symbol: "eye.fill", tint: Palette.distance, title: "Show only this account")
                }
            }

            if !isFile {
                Panel {
                    if connected {
                        ActionRow(showsChevron: false, action: { Task { await store.sync(account: id) } }) {
                            InfoRow(symbol: "arrow.clockwise", tint: Palette.distance, title: store.status.isSyncing ? "Syncing…" : "Sync now")
                        }
                        .disabled(store.status.isSyncing)
                        ActionRow(showsChevron: false, action: { confirmDisconnect = true }) {
                            InfoRow(symbol: "rectangle.portrait.and.arrow.right", tint: Palette.time, title: "Sign out of Zoox")
                        }
                    } else {
                        ActionRow(action: {
                            router.signInTarget = id
                            router.showSignIn = true
                        }) {
                            InfoRow(symbol: "person.crop.circle.badge.plus", tint: Palette.distance, title: "Reconnect Zoox")
                        }
                    }
                }
            }

            Panel(footer: "Removes this account and its saved rides from this phone. Your Zoox account itself is not affected.") {
                ActionRow(showsChevron: false, action: { confirmRemove = true }) {
                    InfoRow(symbol: "trash", tint: Palette.danger, title: "Remove account")
                }
            }
        }
        .zooxPage(account.name)
        .alert("Rename account", isPresented: $renaming) {
            TextField("Name", text: $draft)
            Button("Cancel", role: .cancel) {}
            Button("Save") { store.rename(id, to: draft) }
        }
        .alert("Sign out of Zoox?", isPresented: $confirmDisconnect) {
            Button("Cancel", role: .cancel) {}
            Button("Sign out", role: .destructive) { store.disconnect(id) }
        } message: {
            Text((account.importedRides ?? []).isEmpty
                ? "Its saved rides stay on this phone. You can reconnect any time."
                : "Its synced rides stay on this phone. Manually imported rides are hidden until you sign back in.")
        }
        .alert("Remove \(account.name)?", isPresented: $confirmRemove) {
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) {
                store.remove(id)
                dismiss()
            }
        } message: {
            Text((account.importedRides ?? []).isEmpty
                ? "This deletes its rides from this phone."
                : "This deletes its rides from this phone, including the ones imported from receipts. You'd need the receipt file to add those again.")
        }
    }
}
