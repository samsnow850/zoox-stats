import SwiftUI

struct SettingsView: View {
    @Environment(RideStore.self) private var store
    @Environment(Router.self) private var router
    @State private var confirmDisconnect = false
    @State private var confirmClear = false

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    var body: some View {
        Form {
            if !ZooxConfig.isConfigured {
                Section {
                    InfoRow(symbol: "exclamationmark.triangle.fill", tint: .orange, title: "Sign-in not configured")
                } footer: {
                    Text("Zoox sign-in isn't configured in this build. Fill in ZooxSecrets.swift and rebuild.")
                }
            }

            Section {
                if let tokens = store.tokens {
                    InfoRow(
                        symbol: "person.crop.circle.fill", title: "Connected",
                        subtitle: tokens.phoneNumber.map { "Phone •••• \($0.suffix(4))" }
                    )
                    Button { Task { await store.sync() } } label: {
                        InfoRow(symbol: "arrow.clockwise", title: store.status.isSyncing ? "Syncing…" : "Sync now")
                            .foregroundStyle(.primary)
                    }
                    .disabled(store.status.isSyncing)
                    Button(role: .destructive) { confirmDisconnect = true } label: {
                        InfoRow(symbol: "rectangle.portrait.and.arrow.right", tint: .red, title: "Disconnect")
                            .foregroundStyle(.red)
                    }
                } else {
                    Button { router.showSignIn = true } label: {
                        InfoRow(symbol: "person.crop.circle.badge.plus", title: "Connect Zoox account")
                            .foregroundStyle(.primary)
                    }
                    .buttonStyle(ChevronRowStyle())
                }
            } header: {
                Text("Zoox account")
            } footer: {
                Text(store.tokens != nil
                    ? "Rides refresh each time you open the app, if it has been a few hours since the last sync."
                    : "Sign in with the phone number on your Zoox account. Zoox texts you a code.")
            }

            Section("Your data") {
                InfoRow(symbol: "tray.full.fill", title: "Rides saved", value: Fmt.int(store.rides.count))
                InfoRow(
                    symbol: "clock.arrow.circlepath", title: "Last updated",
                    subtitle: store.source.map { $0 == .zoox ? "From Zoox" : "From a file" },
                    value: store.syncedAt.map { $0.formatted(date: .numeric, time: .omitted) } ?? "–"
                )
                Button { router.showImporter = true } label: {
                    InfoRow(symbol: "square.and.arrow.down", title: "Import a ride file", subtitle: "JSON or CSV")
                        .foregroundStyle(.primary)
                }
                .buttonStyle(ChevronRowStyle())
                if !store.rides.isEmpty {
                    Button(role: .destructive) { confirmClear = true } label: {
                        InfoRow(symbol: "trash", tint: .red, title: "Delete saved rides")
                            .foregroundStyle(.red)
                    }
                }
            }

            Section {
                NavigationLink(value: Route.diagnostics) {
                    InfoRow(symbol: "stethoscope", title: "Diagnostics", subtitle: "Sync details and the structure of your data")
                }
                InfoRow(symbol: "lock.shield.fill", title: "Privacy", value: "On this phone")
                InfoRow(symbol: "info.circle.fill", title: "Version", value: version)
            } header: {
                Text("About")
            } footer: {
                Text("Unofficial and independent: not affiliated with or endorsed by Zoox. It reads your own ride history through an undocumented connection that Zoox can change or block at any time. Everything is kept on this phone and nothing is uploaded.")
            }
        }
        .navigationTitle("Settings")
        .alert("Disconnect Zoox?", isPresented: $confirmDisconnect) {
            Button("Cancel", role: .cancel) {}
            Button("Disconnect", role: .destructive) { store.disconnect() }
        } message: {
            Text("This signs the app out of your Zoox account. Your saved rides stay on this phone.")
        }
        .alert("Delete saved rides?", isPresented: $confirmClear) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) { store.clearData() }
        } message: {
            Text("This removes the ride history stored on this phone. Your Zoox account is not affected.")
        }
    }
}
