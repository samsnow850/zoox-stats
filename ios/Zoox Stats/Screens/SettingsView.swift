import SwiftUI

struct SettingsView: View {
    @Environment(RideStore.self) private var store
    @Environment(Router.self) private var router
    @State private var showPrivacy = false
    @State private var confirmClear = false
    @AppStorage(Appearance.key) private var appearance: Appearance = .system

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    private func subtitle(_ a: Account) -> String {
        if a.source == .import { return "Imported file" }
        var bits: [String] = []
        if let p = a.phoneNumber { bits.append("•••• \(p.suffix(4))") }
        bits.append(store.hasTokens(a.id) ? (a.syncedAt.map { "Synced " + $0.formatted(date: .abbreviated, time: .omitted) } ?? "Not synced yet") : "Signed out")
        return bits.joined(separator: " · ")
    }

    var body: some View {
        ScreenScroll {
            Panel(title: "Widgets") {
                NavRow(route: .widgets) {
                    InfoRow(symbol: "square.grid.2x2.fill", tint: Palette.accent, title: "Your widgets", subtitle: "Choose the stats on your Home and Lock Screen")
                }
                .accessibilityIdentifier("settings-widgets")
            }

            if !store.isDemo {
                if !ZooxConfig.isConfigured {
                    Notice(tone: .warn, text: "Zoox sign-in isn't configured in this build. Fill in ZooxSecrets.swift and rebuild.")
                }

                Panel(
                    title: "Zoox accounts",
                    footer: "Add as many accounts as you like. Switching never signs anyone out: tap an account to show just that one, or choose All accounts."
                ) {
                    if store.accounts.count > 1 { AccountSwitcher() }
                    ForEach(store.accounts) { a in
                        NavRow(route: .account(a.id)) {
                            InfoRow(
                                symbol: a.source == .import ? "doc.fill" : store.hasTokens(a.id) ? "person.crop.circle.fill" : "person.crop.circle.badge.exclamationmark",
                                tint: store.hasTokens(a.id) || a.source == .import ? Palette.distance : Palette.time,
                                title: a.name,
                                subtitle: subtitle(a),
                                value: Fmt.int(a.shownRides.count)
                            )
                        }
                    }
                    ActionRow(action: {
                        router.signInTarget = nil
                        router.showSignIn = true
                    }) {
                        InfoRow(symbol: "plus", tint: Palette.accent, title: "Connect a Zoox account", subtitle: "Verify your number by text message")
                    }
                    if store.accounts.contains(where: { store.hasTokens($0.id) }) {
                        ActionRow(showsChevron: false, action: { Task { await store.sync() } }) {
                            InfoRow(symbol: "arrow.clockwise", tint: Palette.distance, title: store.status.isSyncing ? "Syncing…" : "Sync all accounts")
                        }
                        .disabled(store.status.isSyncing)
                        ActionRow(showsChevron: false, action: { Task { await store.rescanEverything() } }) {
                            InfoRow(symbol: "arrow.triangle.2.circlepath", tint: Palette.time, title: "Rescan every ride", subtitle: "Re-reads your full history from Zoox")
                        }
                        .disabled(store.status.isSyncing)
                    }
                }

            }
            Panel(title: "Demo account") {
                if store.isDemo {
                    ActionRow(action: { router.exitDemo = true }) {
                        InfoRow(symbol: "rectangle.portrait.and.arrow.right", tint: Palette.accent, title: "Sign out of demo", subtitle: "Discard changes to fictional rides")
                    }
                } else {
                    ActionRow(action: { router.showDemo = true }) {
                        InfoRow(symbol: "person.crop.circle", tint: Palette.accent, title: "Demo sign-in", subtitle: "Explore 120 fictional rides")
                    }
                }
            }

            if !store.status.isIdle { SyncBanner() }

            VStack(alignment: .leading, spacing: 8) {
                SectionLabel(title: "Appearance")
                PillSegments(selection: $appearance.animation(.easeInOut), options: Appearance.allCases.map { .init(value: $0, title: $0.title, symbol: $0.symbol) })
                .accessibilityIdentifier("appearance-picker")
                Text(appearance == .system ? "Follows your iPhone's light or dark setting." : "Always \(appearance.title.lowercased()), whatever your iPhone is set to.")
                    .font(AppFont.zoox(13.5, relativeTo: .footnote)).foregroundStyle(Palette.zooxDim).padding(.horizontal, 6)
            }

            if !store.isDemo { FavoritePlacesPanel() }

            Panel(title: "Rides") {
                ActionRow(action: { router.tab = .rides }) {
                    InfoRow(symbol: "tray.full.fill", tint: Palette.distance, title: "View saved rides",
                            subtitle: store.accounts.count > 1 ? "Selected accounts" : nil, value: Fmt.int(store.rides.count))
                }
                if !store.isDemo {
                    ActionRow(action: { router.showImporter = true }) {
                        InfoRow(symbol: "square.and.arrow.down", tint: Palette.money, title: "Import a ride file", subtitle: "JSON or CSV")
                    }
                    .disabled(store.status.isSyncing)
                }
                if !store.rides.isEmpty {
                    NavRow(route: .export) {
                        InfoRow(symbol: "square.and.arrow.up", tint: Palette.place, title: "Export rides", subtitle: "CSV spreadsheet or PDF recap")
                    }
                }
                if !store.isDemo && store.totalRideCount > 0 {
                    ActionRow(showsChevron: false, action: { confirmClear = true }) {
                        InfoRow(symbol: "trash", tint: Palette.danger, title: "Delete all saved rides", subtitle: "Across all accounts")
                    }
                    .disabled(store.status.isSyncing)
                }
            }

            Panel(title: "About") {
                NavRow(route: .diagnostics) {
                    InfoRow(symbol: "stethoscope", tint: Palette.accent, title: "Diagnostics", subtitle: "Sync details and the structure of your data")
                }
                ActionRow(action: { showPrivacy = true }) {
                    InfoRow(symbol: "lock.shield.fill", tint: Palette.distance, title: "Privacy", subtitle: "Data storage and source code")
                }
                InfoRow(symbol: "info.circle.fill", tint: Palette.money, title: "Version", value: version)
            }
        }
        .zooxPage("Settings")
        .sheet(isPresented: $showPrivacy) {
            PrivacySheet().brandSheetStyle([.medium, .large])
        }
        .alert("Delete saved rides?", isPresented: $confirmClear) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                do { try store.clearData() } catch {
                    router.alert = AlertMessage(title: "Couldn’t delete rides", message: error.localizedDescription)
                }
            }
        } message: {
            Text(store.accounts.contains { !($0.importedRides ?? []).isEmpty }
                ? "This removes the ride history stored on this phone, including rides imported from receipts. You'd need the receipt file to add those again. Synced rides may return on the next sync. Your Zoox account is unaffected."
                : "This removes the ride history stored on this phone. Synced rides may return on the next sync. Your Zoox account is unaffected.")
        }
    }
}

private struct PrivacySheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Label("All your data is stored on your device", systemImage: "lock.shield")
                        .font(.zooxHeading)
                    Text("Sign-in and sync contact Firebase and Zoox. Apple Maps provides street maps and satellite imagery and processes place searches and route estimates, including location during a ride.")
                    Link(destination: URL(string: "https://github.com/samsnow850/zoox-stats")!) {
                        Label("View source on GitHub ↗", systemImage: "chevron.left.forwardslash.chevron.right")
                            .font(.zooxHeading)
                    }
                    Text("The app code is MIT-licensed. The repository is currently private.")
                    Text("This app is not affiliated with Zoox in any way").font(.zooxHeading)
                }
                .font(.zooxBody)
                .padding(22)
            }
            .background(Palette.canvas)
            .navigationTitle("Privacy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}
