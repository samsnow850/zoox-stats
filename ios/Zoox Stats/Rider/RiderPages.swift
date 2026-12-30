import MapKit
import SwiftUI

struct RiderDrawer: View {
  @Environment(RiderSession.self) var ride
  var body: some View {
    GeometryReader { geo in
      ScrollView {
        VStack(alignment: .leading, spacing: 0) {
          Button {
            ride.drawer = false
          } label: {
            Text(ride.initials).font(.rider(18, true)).lineLimit(1).minimumScaleFactor(0.65)
              .frame(width: 49, height: 49).riderTile(Palette.float, 17)
          }.accessibilityLabel("Close sidebar")

          Button {
            ride.pages.append(.profile)
          } label: {
            VStack(alignment: .leading, spacing: 8) {
              Text(ride.fullName).font(.rider(33)).multilineTextAlignment(.leading)
              HStack(spacing: 8) {
                Text("View profile")
                RiderGlyph(kind: .back).rotationEffect(.degrees(180)).frame(width: 12, height: 12)
              }.font(.rider(14)).foregroundStyle(Palette.zooxDim)
            }
          }.padding(.top, 6)

          LazyVGrid(
            columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible())], spacing: 16
          ) {
            tile(.history, .history)
            tile(.payment, .card)
            tile(.zones, .map)
            tile(.settings, .settings)
            tile(.help, .help)
          }.padding(.top, 39)

          Spacer(minLength: 32)
          Text("26.49.401").font(.rider(14)).foregroundStyle(Palette.zooxDim)
            .accessibilityLabel("Simulated version 26.49.401")
        }
        .padding(.leading, 20).padding(.trailing, 24)
        .padding(.top, 8).padding(.bottom, 15)
        .frame(minHeight: geo.size.height, alignment: .topLeading)
      }
      .scrollIndicators(.hidden)
      .scrollBounceBehavior(.basedOnSize)
    }
  }

  func tile(_ page: RiderSession.Page, _ icon: RiderGlyph.Kind) -> some View {
    Button {
      ride.pages.append(page)
    } label: {
      VStack(alignment: .leading, spacing: 0) {
        RiderGlyph(kind: icon).frame(width: 20, height: 20).padding(2).foregroundStyle(Palette.zooxDim)
        Spacer(minLength: 8)
        Text(page.rawValue).font(.rider(16)).multilineTextAlignment(.leading)
          .fixedSize(horizontal: false, vertical: true)
      }.padding(12).frame(maxWidth: .infinity, minHeight: 100, alignment: .leading)
        .riderTile(Palette.card, 16)
    }
  }
}

struct RiderPage: View {
  @Environment(RiderSession.self) var ride
  @Environment(RideStore.self) var store
  @Environment(LiveRide.self) var live
  let page: RiderSession.Page
  let exit: () -> Void
  @State private var query = ""
  @State private var results: [RiderStop] = []
  @State private var searching = false
  @FocusState private var focus: Bool
  var body: some View {
    VStack(spacing: 0) {
      if page == .search || page.isShortcut {
        search
      } else {
        Text(page.rawValue).font(.rider(20)).frame(maxWidth: .infinity, minHeight: 68)
          .overlay(alignment: .leading) {
            Button {
              ride.popPage()
            } label: {
              RiderGlyph(kind: page == .pricing || page == .help ? .close : .back).frame(
                width: 24, height: 24
              )
              .frame(width: 60, height: 54)
            }.accessibilityLabel(page == .help ? "Close Help" : "Back")
          }
          .background(
            UnevenRoundedRectangle(bottomLeadingRadius: 36, bottomTrailingRadius: 36).fill(
              Palette.card
            ).ignoresSafeArea(edges: .top))
        ScrollView {
          VStack(alignment: .leading, spacing: 0) { content }.frame(
            maxWidth: .infinity, alignment: .leading
          ).padding(.horizontal, 20).padding(
            .vertical,
            page == .receipt || page == .zones || page == .history || page == .access || page == .settings ? 16 : 32)
        }
        if page == .settings {
          Button(action: exit) {
            Label("Return to Zoox Stats", systemImage: "arrow.left").font(.rider(16, true))
              .frame(maxWidth: .infinity, minHeight: 56)
          }.foregroundStyle(Palette.accent)
        }
      }
    }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Palette.canvas.ignoresSafeArea())
  }
  @ViewBuilder var content: some View {
    @Bindable var r = ride
    switch page {
    case .profile:
      Text(ride.initials).font(.rider(52, true)).foregroundStyle(Color(light: 0x1d1d1d, dark: 0x8bdbc3))
        .frame(width: 130, height: 130).riderTile(Palette.float, 40).overlay(
          RoundedRectangle(cornerRadius: 40).stroke(Palette.hairline, lineWidth: 2)
        ).frame(maxWidth: .infinity).padding(.bottom, 26)
      field("Name", ride.fullName)
      Divider()
      field("Phone number", ride.phoneDisplay)
      Divider()
      field("Email", ride.email)
    case .history:
      let rides =
        ride.completed
        + store.rides.sorted { ($0.startTime ?? .distantPast) > ($1.startTime ?? .distantPast) }
      ForEach(rides.isEmpty ? samples : rides, id: \.self) { item in
        Button {
          ride.receipt = item
          ride.pages.append(.receipt)
        } label: {
          HStack {
            VStack(alignment: .leading, spacing: 5) {
              Text(Stats.placeLabel(item.dropoff))
              Text(item.startTime?.formatted(date: .abbreviated, time: .shortened) ?? "—").font(
                .rider(14)
              ).foregroundStyle(Palette.zooxDim)
            }
            Spacer()
            RiderGlyph(kind: .back).frame(width: 18, height: 18).rotationEffect(.degrees(180))
              .foregroundStyle(Palette.zooxDim)
          }.frame(minHeight: 72).contentShape(Rectangle())
        }
        Divider()
      }
    case .receipt:
      if let item = ride.receipt {
        VStack(alignment: .leading, spacing: 24) {
          TripReceiptHeader(ride: item)
          ZooxStops {
            ZooxStopRow(name: Stats.placeLabel(item.pickup), time: Fmt.time(item.pickupTime))
          } dropoff: {
            ZooxStopRow(name: Stats.placeLabel(item.dropoff), time: Fmt.time(item.displayDropoffTime))
          }
          ZooxRule()
        }
        .task(id: item.id) {
          // Only the built-in examples need a generated drive.
          guard item.id.hasPrefix("sample"), item.path == nil,
                let start = item.pickup.coordinate, let end = item.dropoff.coordinate,
                let route = try? await AppleDrive.find(from: start, to: end, facing: nil),
                !Task.isCancelled, ride.receipt?.id == item.id else { return }
          var sample = item
          sample.path = route.points
          ride.receipt = sample
        }
        HStack {
          Text("Fare").foregroundStyle(Palette.zooxDim)
          Spacer()
          FareLabel(ride: item, font: .rider(18, true))
        }.padding(.vertical, 16)
        if item.vehicleKey != nil {
          Divider()
          HStack {
            Text("Vehicle").foregroundStyle(Palette.zooxDim)
            Spacer()
            Text(item.vehicleDisplayName).font(.rider(16, true))
          }.padding(.vertical, 16)
        }
      }
    case .serviceHours:
      RiderServiceHours()
    case .zones:
      let activeCities: [String] = {
        var list = ["San Francisco", "Las Vegas"]
        for area in ZooxZone.areas where (ride.cityRideCounts[area.id] ?? 0) > 0 && !list.contains(area.city) {
          list.append(area.city)
        }
        return list
      }()
      ForEach(activeCities, id: \.self) { city in
        let area = ZooxZone.areas.first(where: { $0.city == city })
        let count = area.flatMap { ride.cityRideCounts[$0.id] } ?? 0
        VStack(alignment: .leading, spacing: 9) {
          HStack {
            Text(city)
            Spacer()
            if count > 0 {
              Text("\(count) \(count == 1 ? "ride" : "rides")").font(.rider(14, true))
                .foregroundStyle(Palette.accent)
            }
          }
          HStack {
            Text("Monday - Sunday")
            Spacer()
            Text(city == "Las Vegas" ? "6:00 AM - 3:00 AM" : "6:00 AM - 2:00 AM")
          }.font(.rider(14)).foregroundStyle(Palette.zooxDim)
          RiderZone(city: city, home: false).frame(height: 185).padding(.top, 8)
        }.padding(16).riderTile().padding(.bottom, 12)
      }
      Text("Coming soon").font(.rider(18, true)).foregroundStyle(Palette.zooxDim).padding(
        .vertical, 14)
      ForEach(["Los Angeles", "Austin", "Atlanta", "Miami"].filter { !activeCities.contains($0) }, id: \.self) { city in
        Text(city).padding(.horizontal, 16).frame(
          maxWidth: .infinity, minHeight: 78, alignment: .leading
        ).riderTile(Palette.soft).padding(.bottom, 12)
      }
    case .payment:
      Text("Selected payment").font(.rider(24)).padding(.bottom, 30)
      HStack(spacing: 15) {
        RiderBrand(card: ride.selectedCard)
        VStack(alignment: .leading) {
          Text(ride.wallet)
          if let card = ride.selectedCard {
            Text("Expiration date: **\(card.expiry)**").font(.rider(14)).foregroundStyle(Palette.zooxDim)
          }
        }
      }
      RiderPaymentButton {
        Text("Manage payments").font(.rider(16, true)).padding(.horizontal, 20).frame(height: 48)
          .overlay(RoundedRectangle(cornerRadius: 16).stroke(Palette.zooxDim, lineWidth: 2))
      }.padding(.vertical, 38)
      Text(
        ride.active
          ? "Payment method updates will be available after your trip ends."
          : "Preview only. No charges will be made."
      ).font(.rider(14)).foregroundStyle(Palette.zooxDim)
    case .settings:
      row(.access)
      Divider()
      RiderAccountButton(action: .logout)
      Divider()
      RiderAccountButton(action: .delete)
    case .access:
      Toggle("Wheelchair user", isOn: $r.wheelchair).frame(minHeight: 64)
      Divider()
      Button { ride.pages.append(.providers) } label: {
        HStack {
          Text("View WAV providers")
          Spacer()
          RiderGlyph(kind: .back).frame(width: 18, height: 18).rotationEffect(.degrees(180))
            .foregroundStyle(Palette.zooxDim)
        }.frame(minHeight: 64).contentShape(Rectangle())
      }
    case .providers: RiderProviders()
    case .manual: RiderFeed(manual: true)
    case .help: RiderHelp()
    case .preview:
      Text("Ride preview").font(.rider(24))
      Text(
        ride.hasRealData
          ? "Uses your synced Zoox rides, saved nicknames, fleet plates, and live trips when available. Bookings and vehicle controls remain simulated. Open \(ride.initials) → Settings to return to Zoox Stats."
          : "Bookings, directions, and vehicle controls are simulated. Choose a stage below to preview it. Open \(ride.initials) → Settings to return to Zoox Stats."
      ).font(.rider(16)).foregroundStyle(Palette.zooxDim).padding(.vertical)
      if ride.hasLiveTrip && ride.detachedFromLive {
        Button("Return to live ride") {
          ride.rejoinLiveTrip(live: live)
        }.riderCTA().padding(.bottom, 12)
      }
      row(.pricing)
      Divider()
      row(.zones)
      Divider()
      Toggle("Pause simulation", isOn: $r.paused).padding(.vertical)
      ForEach(RiderSession.Phase.allCases, id: \.self) { phase in
        Button {
          ride.drawer = false
          ride.pages = []
          ride.go(phase, detachLive: true)
        } label: {
          HStack {
            Text(phase.rawValue)
            Spacer()
            if phase == ride.phase { Image(systemName: "checkmark") }
          }.frame(minHeight: 48)
        }
        Divider()
      }
    case .pricing:
      VStack(alignment: .leading, spacing: 22) {
        Text("Las Vegas").font(.rider(18, true))
        Text("Total price is based on:")
        Text(
          "• Base fare of $12 + $1.50/mile + $0.40/min\n• Variable charges, such as resort pick-up/drop-off fees, special event fees (up to $40 to and from some event spaces), airport fees, or toll fees.\n• 3% Transportation Connection Tax"
        )
        Text(
          "Your price is based on the best route. We won't charge you more if we take a different route or if the ride takes longer than expected. Your upfront price or final adjusted price may be subject to dynamic multipliers to account for marketplace factors, including supply and demand patterns."
        )
        Divider()
        Text("San Francisco, Austin, Miami").font(.rider(18, true))
        Text("For a limited time, Zoox rides are free. Enjoy your trip!")
        Text(
          "While we don't currently charge for rides, we may ask that you add a payment method to your account."
        )
        Text(
          "After your ride, you can help us refine our service by sharing your feedback. Thanks for riding with Zoox!"
        )
      }.font(.rider(16))
    case .search, .homeShortcut, .workShortcut: EmptyView()
    }
  }
  func row(_ target: RiderSession.Page) -> some View {
    Button { ride.pages.append(target) } label: {
      HStack {
        Text(target.rawValue)
        Spacer()
        RiderGlyph(kind: .back).frame(width: 18, height: 18).rotationEffect(.degrees(180))
          .foregroundStyle(Palette.zooxDim)
      }.frame(minHeight: 64).contentShape(Rectangle())
    }
  }
  func field(_ name: String, _ value: String) -> some View {
    VStack(alignment: .leading, spacing: 5) {
      Text(name).font(.rider(14)).foregroundStyle(Palette.zooxDim)
      Text(value)
    }.padding(.vertical, 14)
  }
  var samples: [Ride] {
    let hermann = Place(name: "208 Hermann Street", lat: 37.7706, lng: -122.429)
    let roosevelt = Place(name: "28 Roosevelt Way", lat: 37.7672, lng: -122.438)
    let embarcadero = Place(name: "1812 The Embarcadero", lat: 37.8067, lng: -122.4056)
    return [
      hermann, roosevelt, embarcadero,
      Place(name: "1298 La Playa Street", lat: 37.7636, lng: -122.5093),
      embarcadero, Place(name: "4109 18th Street", lat: 37.7609, lng: -122.4357),
      roosevelt, Place(name: "41 Steuart Street", lat: 37.7939, lng: -122.3939),
      Place(name: "496b Castro Street", lat: 37.761, lng: -122.435),
      Place(name: "2215 Mariposa Street", lat: 37.7634, lng: -122.4057),
      Place(name: "170 Duncan Street", lat: 37.7465, lng: -122.4246),
    ].enumerated().map { i, destination in
      let date = Calendar.current.date(
        from: DateComponents(
          year: 2026, month: 12, day: i < 6 ? 23 : 22,
          hour: i < 6 ? [16, 16, 15, 14, 13, 13][i] : 23 - (i - 6),
          minute: [58, 8, 13, 17, 33, 17, 36, 35, 2, 56, 50][i]))!
      return Ride(
        id: "sample\(i)", startTime: date, pickupTime: date, endTime: date.addingTimeInterval(1500), durationMinutes: 25,
        pickup: Place(name: "1106 Pacific Avenue", lat: 37.7961, lng: -122.4131),
        dropoff: destination)
    }
  }
  var search: some View {
    VStack(alignment: .leading, spacing: 20) {
      HStack {
        Button {
          ride.popPage()
        } label: {
          RiderGlyph(kind: .back).frame(width: 18, height: 18).frame(width: 32, height: 44)
            .accessibilityLabel("Back")
        }
        TextField(
          page.isShortcut
            ? "Set " + page.rawValue + " address" : ride.pickingOrigin ? "Pickup" : "Where to?",
          text: $query
        ).focused($focus)
          .autocorrectionDisabled()
        if !query.isEmpty {
          Button {
            query = ""
          } label: {
            Image(systemName: "xmark.circle")
          }
        }
      }.padding(.horizontal, 8).frame(height: 54).riderTile(Palette.float).overlay(
        RoundedRectangle(cornerRadius: 18).stroke(Palette.zooxDim))
      Button {
        ride.pinShortcut = page.isShortcut ? page : nil
        ride.pages = []
        ride.go(.pin)
      } label: {
        Label("Set on map", systemImage: "map.fill").frame(minHeight: 52)
      }
      Text(query.isEmpty ? "Recents" : "Results").font(.rider(16, true)).foregroundStyle(
        Palette.zooxDim)
      ScrollView {
        ForEach(results, id: \.self) { stop in
          Button {
            ride.selectPlace(stop, for: page)
          } label: {
            HStack(spacing: 14) {
              Image(systemName: query.isEmpty ? "clock.fill" : "mappin.circle.fill")
              VStack(alignment: .leading) {
                Text(stop.name)
                Text(stop.addressLine).lineLimit(1)
                  .font(.rider(14)).foregroundStyle(Palette.zooxDim)
              }
              Spacer()
            }.padding(.vertical, 12).contentShape(Rectangle())
          }
        }
        if searching { ProgressView() } else if results.isEmpty { Text("No results") }
      }
    }.padding(20).onAppear { focus = true }.task(id: query) {
      let local = ride.knownStops.filter {
        query.isEmpty
          || $0.name.localizedCaseInsensitiveContains(query)
          || ($0.subtitle?.localizedCaseInsensitiveContains(query) ?? false)
      }
      results = query.isEmpty ? ride.recents : local
      searching = false
      guard query.count >= 3 else { return }
      searching = true
      do {
        try await Task.sleep(for: .milliseconds(350))
        let searchCenter = ride.hasRealLocation ? ride.userLocation : ride.homeArea.center
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        request.region = MKCoordinateRegion(
          center: searchCenter.clLocation, latitudinalMeters: 20000,
          longitudinalMeters: 20000)
        let items = try await MKLocalSearch(request: request).start().mapItems
        guard !Task.isCancelled else { return }
        for item in items {
          let c: CLLocationCoordinate2D
          let subtitle: String?
          if #available(iOS 26, *) {
            c = item.location.coordinate
            subtitle = item.address?.shortAddress
          } else {
            c = item.placemark.coordinate
            subtitle = item.placemark.title
          }
          let coord = Coordinate(lat: c.latitude, lng: c.longitude)
          let nearCity = RiderSession.distanceMeters(coord, searchCenter) < 30000 || ZooxZone.contains(coord)
          if let name = item.name, !results.contains(where: { $0.name == name }), nearCity {
            results.append(.init(name, c.latitude, c.longitude, subtitle: subtitle))
          }
        }
      } catch {}
      if !Task.isCancelled { searching = false }
    }
  }
}
