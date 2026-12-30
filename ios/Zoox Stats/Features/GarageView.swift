import SwiftUI

/// The Zoox illustration on a tinted backdrop. Each vehicle gets its own color, picked from its key.
struct VehicleArt: View {
    let key: String
    var height: CGFloat = 96

    static let tints: [Color] = [Luna.mint, Luna.lavender, Luna.amber, Luna.sage, Luna.coral]

    var tint: Color {
        let sum = key.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }
        return Self.tints[abs(sum) % Self.tints.count]
    }

    var body: some View {
        ZStack {
            tint
            Circle().fill(.white.opacity(0.18)).frame(width: height * 1.4).offset(x: height * 0.55, y: -height * 0.35)
            ZooxVehicleImage()
                .frame(height: height * 0.86)
                .shadow(color: .black.opacity(0.35), radius: 8, y: 6)
                .offset(y: height * 0.05)
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .clipped()
    }
}

/// Plate in a small license-plate frame.
struct PlateBadge: View {
    let plate: String
    var body: some View {
        Text(plate.uppercased())
            .font(.system(size: 12, weight: .heavy, design: .monospaced))
            .tracking(1.2)
            .foregroundStyle(Luna.ink)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Luna.cream, in: .rect(cornerRadius: 5, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Luna.ink.opacity(0.25), lineWidth: 1) }
    }
}

/// Every Zoox you've ridden in, like a collection.
struct GarageView: View {
    enum Sort: String, CaseIterable { case rides = "Most rides", recent = "Recent", newest = "Newest" }
    @Environment(RideStore.self) private var store
    @State private var sort: Sort = .rides

    var body: some View {
        let now = Date()
        let fleet = Fleet.summary(store.rides, now: now)
        let list = sorted(fleet.vehicles)
        ScreenScroll {
            if fleet.vehicles.isEmpty {
                EmptyStateView(symbol: "car.2", title: "No vehicles yet", message: "Zoox didn't send vehicle names or plates for your rides, so there's nothing to collect yet.")
                    .frame(minHeight: 400)
            } else {
                header(fleet)
                PillSegments(selection: $sort, options: Sort.allCases.map { .init(value: $0, title: $0.rawValue) }, compact: true)
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(list) { v in
                        NavigationLink(value: Route.vehicle(v.key)) { VehicleCard(vehicle: v, isNew: v.isNew(now: now)) }
                            .buttonStyle(PressScaleStyle())
                    }
                }
            }
        }
        .zooxPage("Your fleet")
    }

    private func sorted(_ v: [VehicleProfile]) -> [VehicleProfile] {
        switch sort {
        case .rides: v
        case .recent: v.sorted { ($0.lastSeen ?? .distantPast) > ($1.lastSeen ?? .distantPast) }
        case .newest: v.sorted { ($0.firstSeen ?? .distantPast) > ($1.firstSeen ?? .distantPast) }
        }
    }

    private func header(_ f: Fleet.Summary) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("VEHICLES FOUND").font(AppFont.title(11)).tracking(1.3).foregroundStyle(Palette.zooxDim)
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                RollingNumberText(metric: .fleetSize, text: Fmt.int(f.vehicles.count)).font(AppFont.display(84)).lineLimit(1).minimumScaleFactor(0.5)
                if f.newThisWeek > 0 {
                    Text("+\(f.newThisWeek) NEW THIS WEEK")
                        .font(AppFont.title(11)).foregroundStyle(Palette.accent)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Palette.accent.opacity(0.14), in: .capsule)
                }
            }
            HStack(spacing: 0) {
                mini(Fmt.int(f.ridesWithVehicle), "rides")
                mini(f.vehicles.isEmpty ? "–" : Fmt.fixed(Double(f.ridesWithVehicle) / Double(f.vehicles.count), 1), "per vehicle")
                mini(Fmt.int(f.vehicles.filter { $0.rides >= 2 }.count), "rode twice+")
            }
            if let fav = f.favorite, fav.rides > 1 {
                Text("Your regular is \(fav.name), with \(Fmt.rides(fav.rides)) together.")
                    .font(AppFont.zoox(13.5, relativeTo: .footnote)).foregroundStyle(Palette.zooxDim)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(radius: 28)
    }

    private func mini(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            RollingNumberText(metric: .row(section: "Fleet", label: label), text: value).font(AppFont.display(26))
            Text(label.uppercased()).font(.system(size: 10, weight: .semibold)).tracking(0.8).foregroundStyle(Palette.zooxDim)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct VehicleCard: View {
    let vehicle: VehicleProfile
    let isNew: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VehicleArt(key: vehicle.key, height: 88)
                .overlay(alignment: .topLeading) {
                    HStack {
                        Text("#\(vehicle.rank)").font(AppFont.title(11)).foregroundStyle(Luna.ink.opacity(0.7))
                        Spacer()
                        if isNew {
                            Text("NEW").font(AppFont.title(10)).foregroundStyle(Luna.mint)
                                .padding(.horizontal, 7).padding(.vertical, 3)
                                .background(Luna.ink, in: .capsule)
                        }
                    }
                    .padding(10)
                }
            VStack(alignment: .leading, spacing: 6) {
                if let plate = vehicle.plate {
                    PlateBadge(plate: plate)
                } else {
                    Text(vehicle.name).font(AppFont.title(15))
                }
                Spacer(minLength: 0)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(vehicle.rides)").font(AppFont.display(26)).foregroundStyle(.primary)
                    Text(vehicle.rides == 1 ? "ride" : "rides").font(AppFont.zoox(12.5, relativeTo: .caption)).foregroundStyle(Palette.zooxDim)
                    Spacer()
                    Text(vehicle.lastDay.map { Fmt.dateShort($0) } ?? "").font(.caption2).foregroundStyle(Palette.faint)
                }
            }
            .padding(12)
        }
        .frame(height: 210, alignment: .top)
        .cardSurface(radius: 22)
        .clipShape(.rect(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
