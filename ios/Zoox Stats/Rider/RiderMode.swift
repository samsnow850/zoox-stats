import CoreLocation
import SwiftUI

extension Font {
  static func rider(_ size: CGFloat, _ bold: Bool = false) -> Font {
    .custom(bold ? "RiderSans-SemiBold" : "RiderSans-Regular", size: size, relativeTo: .body)
  }
}

extension View {
  func riderTile(_ color: Color = Palette.card, _ radius: CGFloat = 18) -> some View {
    background(color, in: RoundedRectangle(cornerRadius: radius))
  }
  func riderSquare() -> some View {
    frame(width: 48, height: 48).riderTile(Palette.float, 16).overlay(
      RoundedRectangle(cornerRadius: 16).stroke(Palette.hairline.opacity(0.45))
    ).shadow(color: .black.opacity(0.16), radius: 7, y: 2)
  }
  func riderCTA() -> some View {
    font(.rider(18, true)).frame(maxWidth: .infinity, minHeight: 56).foregroundStyle(Palette.canvas)
      .riderTile(Color(light: 0x1D1D1D, dark: 0x8BDBC3), 21)
  }
}

struct RiderStop: Hashable, Codable {
  var name: String
  var point: Coordinate
  var subtitle: String?

  init(_ name: String, _ lat: Double, _ lng: Double, subtitle: String? = nil) {
    self.name = name
    self.point = Coordinate(lat: lat, lng: lng)
    self.subtitle = subtitle
  }

  var addressLine: String {
    if let subtitle, !subtitle.isEmpty { return subtitle }
    if let area = ZooxZone.area(containing: point) {
      let state = USOutline.stateNames[area.state] ?? area.state
      return "\(area.city), \(state)"
    }
    return point.lng > -118 ? "Las Vegas, Nevada" : "San Francisco, California"
  }

  static let henry = Self("275 Henry Street", 37.76654, -122.43628, subtitle: "275 Henry Street, San Francisco, California")
  static let luxor = Self("Luxor", 36.0955, -115.176, subtitle: "Las Vegas, Nevada")
  static let safeway = Self("Safeway", 37.7686, -122.427, subtitle: "2020 Market Street, San Francisco, California")
  static let options = [
    henry, safeway,
    Self("Ocean Beach", 37.7694, -122.511, subtitle: "San Francisco, California"),
    Self("900 Folsom Street", 37.7814, -122.4037, subtitle: "900 Folsom Street, San Francisco, California"),
    Self("Golden Gate Bridge", 37.8077, -122.475, subtitle: "San Francisco, California"),
    Self("1812 The Embarcadero", 37.8071, -122.4057, subtitle: "1812 The Embarcadero, San Francisco, California"),
    luxor,
  ]
}

@MainActor
@Observable final class RiderSession {
  enum Phase: String, CaseIterable {
    case home = "Home"
    case pin = "Set on map"
    case review = "Your trip"
    case pickup = "Select pickup"
    case drop = "Select drop-off"
    case finding = "Finding your Zoox"
    case approaching = "On the way"
    case ready = "Ready for you!"
    case boarding = "Hop in and get comfy"
    case start = "Let's hit the road"
    case travel = "Riding"
    case soon = "Arriving soon"
    case arrived = "We've arrived!"
    case ended = "Your ride has ended"
    case rating = "Thanks for riding!"
    case canceled = "Your ride was canceled"
  }

  enum Page: String, Hashable {
    case profile = "Profile"
    case history = "Trip history"
    case payment = "Payment methods"
    case zones = "Where to ride"
    case serviceHours = "Service hours"
    case settings = "Settings"
    case help = "Help"
    case pricing = "Ride pricing"
    case access = "Accessibility"
    case receipt = "Trip details"
    case providers = "WAV providers"
    case preview = "Ride preview"
    case manual = "Rider manual"
    case search = "Where to?"
    case homeShortcut = "Home"
    case workShortcut = "Work"
    var isShortcut: Bool { self == .homeShortcut || self == .workShortcut }
  }

  enum Overlay { case details, walking, theme, cast, capacity }

  // MARK: Navigation & UI state

  var phase: Phase = .home
  var pages: [Page] = []

  func popPage() {
    _ = pages.popLast()
  }

  var drawer = false
  var overlay: Overlay?
  var destination = RiderStop.henry
  var pickupIndex = 0
  var dropIndex = 0
  var startTime = Date()
  var elapsed = 0
  var rating = 0
  var theme = "Violet"
  var cards = [RiderCard.sample]
  var selectedCardID: UUID? = RiderCard.sample.id
  var selectedCard: RiderCard? { cards.first { $0.id == selectedCardID } }
  var wallet: String { selectedCard?.label ?? "Apple Pay" }
  var wheelchair = false
  var paused = false
  var chime = false
  var notice = false
  var completed: [Ride] = []
  var receipt: Ride?
  var pinShortcut: Page?
  var pickingOrigin = false
  var customOrigin: RiderStop?

  // The preview profile stays separate from the linked ride history.
  let firstName = "Samuel"
  let fullName = "Samuel Snow"
  let initials = "SS"
  let phoneDisplay = "628-278-0365"
  let email = "samuelerzhansnow@gmail.com"

  // MARK: Real data synced from RideStore & LiveRide

  private(set) var activeCity = "San Francisco"
  private(set) var userLocation = RiderStop.henry.point
  private(set) var hasRealLocation = false
  private(set) var hasRealData = false
  private(set) var realRides: [Ride] = []
  private(set) var recents: [RiderStop] = [.henry, .safeway]
  private(set) var knownStops: [RiderStop] = RiderStop.options
  private(set) var cityRideCounts: [String: Int] = [:]
  private(set) var defaultPlate = "93258N4"
  private(set) var activePlate = "93258N4"

  // MARK: Real route & historical trip matching

  private(set) var routePoints: [Coordinate] = []
  private(set) var estimatedDriveMinutes: Int?
  private(set) var estimatedMiles: Double?
  private(set) var matchedHistoricalFareCents: Int?
  private(set) var matchedHistoricalRoute: [Coordinate]?

  // MARK: Real live ride mirroring

  private(set) var mirroringLive = false
  private(set) var hasLiveTrip = false
  private(set) var liveIsDemo = false
  private(set) var liveVehicle: Coordinate?
  private(set) var liveHeading: Double?
  private(set) var liveAhead: [Coordinate] = []
  private(set) var liveTrail: [Coordinate] = []
  private(set) var liveArrival: Date?
  private(set) var livePickupStop: RiderStop?
  private(set) var liveDropStop: RiderStop?
  private(set) var liveIsPullingOver = false
  private(set) var detachedFromLive = false
  private var mirroredTripId: String?

  // MARK: Shortcuts (persisted + auto-seeded from PlaceNicknames)

  private static let shortcutKey = "rider.shortcuts"
  private static let removedShortcutKey = "rider.shortcuts.removed"
  private(set) var shortcuts: [String: RiderStop] = {
    guard let data = UserDefaults.standard.data(forKey: RiderSession.shortcutKey) else {
      return [:]
    }
    return (try? JSONDecoder().decode([String: RiderStop].self, from: data)) ?? [:]
  }()
  private var removedShortcuts: Set<String> = {
    Set(UserDefaults.standard.stringArray(forKey: RiderSession.removedShortcutKey) ?? [])
  }()

  func updateShortcut(_ page: Page, stop: RiderStop?) {
    guard page.isShortcut else { return }
    shortcuts[page.rawValue] = stop
    if stop == nil {
      removedShortcuts.insert(page.rawValue)
    } else {
      removedShortcuts.remove(page.rawValue)
    }
    UserDefaults.standard.set(try? JSONEncoder().encode(shortcuts), forKey: Self.shortcutKey)
    UserDefaults.standard.set(Array(removedShortcuts), forKey: Self.removedShortcutKey)
  }

  func selectPlace(_ stop: RiderStop, for page: Page?) {
    guard let page, page.isShortcut else {
      choose(stop)
      return
    }
    updateShortcut(page, stop: stop)
    pages = []
    go(.home)
  }

  // MARK: Sync from real RideStore & LiveRide

  func sync(store: RideStore, live: LiveRide) {
    let rides = Selectors.newestFirst(store.rides)
    realRides = rides
    if let id = receipt?.id, let refreshed = rides.first(where: { $0.id == id }) {
      receipt = refreshed
    }
    hasRealData = !rides.isEmpty || store.isConnected
    cityRideCounts = ZooxZone.ridesByArea(rides)

    // Real fleet plate for default vehicle.
    if let plate = rides.lazy.compactMap(\.displayPlate).first {
      defaultPlate = plate.uppercased()
      if !mirroringLive && phase == .home {
        activePlate = defaultPlate
      }
    }

    // Real location (live GPS > latest ride coordinate > fallback).
    if let gps = live.location.coordinate {
      userLocation = gps
      hasRealLocation = true
    } else if let latestCoord = rides.lazy.compactMap({ $0.dropoff.coordinate ?? $0.pickup.coordinate }).first {
      userLocation = latestCoord
      hasRealLocation = false
    } else {
      userLocation = RiderStop.henry.point
      hasRealLocation = false
    }

    // Active city from real GPS, latest ride, or busiest Zoox zone.
    if let area = ZooxZone.area(containing: userLocation) {
      activeCity = area.city
    } else if let latestArea = rides.lazy.compactMap({ HomeData.city(of: $0) }).first {
      activeCity = latestArea.city
    } else if let topId = cityRideCounts.max(by: { $0.value < $1.value })?.key,
              let area = ZooxZone.areas.first(where: { $0.id == topId }) {
      activeCity = area.city
    } else {
      activeCity = "San Francisco"
    }

    // Real recents & searchable known stops from ride history.
    var seenNames = Set<String>()
    var builtRecents: [RiderStop] = []
    var builtKnown: [RiderStop] = []

    func addStop(_ place: Place, toRecents: Bool) {
      guard let coord = place.coordinate else { return }
      let label = Stats.placeLabel(place)
      let key = label.lowercased()
      guard !key.isEmpty, key != "unknown" else { return }
      let area = ZooxZone.area(containing: coord)
      let cityLine = area.map { "\($0.city), \(USOutline.stateNames[$0.state] ?? $0.state)" }
      let rawAddr = place.name?.trimmingCharacters(in: .whitespacesAndNewlines)
      let sub: String?
      if let rawAddr, !rawAddr.isEmpty, rawAddr.lowercased() != key {
        sub = cityLine.map { "\(rawAddr), \($0)" } ?? rawAddr
      } else {
        sub = cityLine
      }
      let stop = RiderStop(label, coord.lat, coord.lng, subtitle: sub)
      if seenNames.insert(key).inserted {
        builtKnown.append(stop)
        if toRecents && builtRecents.count < 10 {
          builtRecents.append(stop)
        }
      }
    }

    for r in rides {
      addStop(r.dropoff, toRecents: true)
      addStop(r.pickup, toRecents: false)
    }
    recents = builtRecents.isEmpty ? [.henry, .safeway] : builtRecents
    for fallback in RiderStop.options where seenNames.insert(fallback.name.lowercased()).inserted {
      builtKnown.append(fallback)
    }
    knownStops = builtKnown

    // Auto-seed Home & Work shortcuts from real PlaceNicknames if not manually set or removed.
    seedShortcutFromNicknames(page: .homeShortcut, rides: rides, nicknames: store.nicknames)
    seedShortcutFromNicknames(page: .workShortcut, rides: rides, nicknames: store.nicknames)

    // Live ride mirroring!
    if let trip = live.trip {
      hasLiveTrip = true
      if mirroredTripId != trip.id {
        mirroredTripId = trip.id
        detachedFromLive = false
      }
      if !detachedFromLive {
        applyLiveTrip(trip, live: live)
      }
    } else {
      hasLiveTrip = false
      if mirroringLive {
        let wasRiding = phase == .travel || phase == .soon || phase == .arrived
        clearLiveMirror()
        go(wasRiding ? .rating : .home)
      }
      mirroredTripId = nil
      detachedFromLive = false
    }
  }

  func rejoinLiveTrip(live: LiveRide) {
    guard let trip = live.trip else { return }
    detachedFromLive = false
    pages = []
    drawer = false
    overlay = nil
    applyLiveTrip(trip, live: live)
  }

  private func applyLiveTrip(_ trip: LiveTrip, live: LiveRide) {
    mirroringLive = true
    liveIsDemo = live.mode == .demo
    activePlate = trip.plate?.uppercased() ?? "Zoox"
    liveVehicle = live.vehicle
    liveHeading = live.heading
    liveAhead = live.ahead
    liveTrail = live.trail
    liveArrival = live.arrival
    liveIsPullingOver = trip.isPullingOver

    if let pCoord = live.pickup {
      livePickupStop = RiderStop(Stats.placeLabel(trip.pickup), pCoord.lat, pCoord.lng, subtitle: trip.pickup.name)
    }
    if let dCoord = live.dropoff {
      let dropStop = RiderStop(Stats.placeLabel(trip.dropoff), dCoord.lat, dCoord.lng, subtitle: trip.dropoff.name)
      liveDropStop = dropStop
      destination = dropStop
    }

    let nextPhase: Phase
    switch trip.phase {
    case .finding: nextPhase = .finding
    case .toPickup: nextPhase = .approaching
    case .atPickup: nextPhase = .ready
    case .riding: nextPhase = trip.isPullingOver ? .soon : .travel
    }
    if phase != nextPhase {
      overlay = nil
      elapsed = 0
      phase = nextPhase
      notice = nextPhase == .ready || nextPhase == .approaching
    }
  }

  private func clearLiveMirror() {
    mirroringLive = false
    liveIsDemo = false
    liveVehicle = nil
    liveHeading = nil
    liveAhead = []
    liveTrail = []
    liveArrival = nil
    livePickupStop = nil
    liveDropStop = nil
    liveIsPullingOver = false
  }

  private func seedShortcutFromNicknames(page: Page, rides: [Ride], nicknames: [String: String]) {
    let title = page.rawValue
    guard shortcuts[title] == nil, !removedShortcuts.contains(title) else { return }
    let targetKeys = Set(
      nicknames.compactMap { key, nick in
        nick.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(title) == .orderedSame ? key : nil
      }
    )
    guard !targetKeys.isEmpty else { return }
    for r in rides {
      for place in [r.dropoff, r.pickup] {
        if let key = Stats.placeKey(place), targetKeys.contains(key), let coord = place.coordinate {
          let label = place.name ?? title
          shortcuts[title] = RiderStop(label, coord.lat, coord.lng)
          return
        }
      }
    }
  }

  // MARK: Derived trip data (real data first, graceful fallback)

  var homeArea: ServiceArea {
    ZooxZone.areas.first(where: { $0.city == activeCity }) ?? ZooxZone.areas[0]
  }

  var vegas: Bool {
    if let area = ZooxZone.area(containing: destination.point) {
      return area.id == "lasVegas"
    }
    return destination.point.lng > -118
  }

  var pickups: [RiderStop] {
    if mirroringLive, let livePickupStop { return [livePickupStop] }
    if let customOrigin {
      var list = [customOrigin]
      for near in realPickupsNear(customOrigin.point, limit: 2) where !Self.sameSpot(near.point, customOrigin.point) {
        list.append(near)
      }
      if list.count == 1 {
        list.append(RiderStop("Nearby pickup", customOrigin.point.lat + 0.0008, customOrigin.point.lng))
      }
      return list
    }

    // Prefer real pickup spots in the destination's city (closest to the user or from past rides to this destination).
    let destAreaId = ZooxZone.area(containing: destination.point)?.id
    let userInDestCity = destAreaId == nil || ZooxZone.area(containing: userLocation)?.id == destAreaId
    let historicalPickups = matchingHistoricalRides(for: destination)
      .compactMap { ride -> RiderStop? in
        guard let c = ride.pickup.coordinate else { return nil }
        return RiderStop(Stats.placeLabel(ride.pickup), c.lat, c.lng, subtitle: ride.pickup.name)
      }

    var candidates: [RiderStop] = []
    if userInDestCity {
      candidates.append(contentsOf: realPickupsNear(userLocation, inArea: destAreaId, maxMeters: 1500, limit: 3))
    }
    for h in historicalPickups where !candidates.contains(where: { Self.sameSpot($0.point, h.point) }) {
      candidates.append(h)
      if candidates.count >= 3 { break }
    }
    if candidates.isEmpty, userInDestCity, hasRealLocation {
      candidates.append(RiderStop("Nearby pickup", userLocation.lat + 0.0004, userLocation.lng - 0.0003))
    }
    if !candidates.isEmpty {
      return candidates
    }

    // Fallback sample pickups when no real rides exist in this city.
    if destination == .safeway { return [.init("28 Roosevelt Way", 37.7672, -122.438)] }
    if vegas {
      return [
        .init("Resorts World - Casino", 36.1341, -115.1667),
        .init("Las Vegas Boulevard", 36.133, -115.164),
      ]
    }
    if destination.name == "Golden Gate Bridge" {
      return [
        .init("1226 Upton Avenue", 37.801, -122.472),
        .init("Lincoln Boulevard", 37.803, -122.471),
      ]
    }
    return [
      .init("232 Hermann Street", 37.7706, -122.4301),
      .init("4130 18th Street", 37.7608, -122.4356),
    ]
  }

  var drops: [RiderStop] {
    if mirroringLive, let liveDropStop { return [liveDropStop] }
    let historicalDrops = matchingHistoricalRides(for: destination)
      .compactMap { ride -> RiderStop? in
        guard let c = ride.dropoff.coordinate else { return nil }
        return RiderStop(Stats.placeLabel(ride.dropoff), c.lat, c.lng, subtitle: ride.dropoff.name)
      }
    var unique: [RiderStop] = []
    for d in historicalDrops where !unique.contains(where: { Self.sameSpot($0.point, d.point) }) {
      unique.append(d)
      if unique.count >= 2 { break }
    }
    if !unique.isEmpty { return unique }

    if destination == .safeway { return [.init("208 Hermann Street", 37.7706, -122.429)] }
    switch destination.name {
    case "275 Henry Street":
      return [
        .init("89 Roosevelt Way", 37.7668, -122.4373),
        .init("28 Roosevelt Way", 37.7672, -122.438),
      ]
    case "900 Folsom Street": return [.init("422 Tehama Street", 37.7819, -122.4054)]
    case "Golden Gate Bridge": return [.init("967 Hoffman Street", 37.8025, -122.473)]
    case "Luxor": return [.init("Luxor - North Entrance", 36.097, -115.175)]
    default: return [destination]
    }
  }

  var pickup: RiderStop {
    let list = pickups
    return list[min(max(0, pickupIndex), max(0, list.count - 1))]
  }

  var drop: RiderStop {
    let list = drops
    return list[min(max(0, dropIndex), max(0, list.count - 1))]
  }

  var walkStart: Coordinate {
    if hasRealLocation, Self.distanceMeters(userLocation, pickup.point) < 1500 {
      return userLocation
    }
    return Coordinate(lat: pickup.point.lat - 0.0003, lng: pickup.point.lng + 0.0006)
  }

  var pickupWalkMeters: Double { Self.distanceMeters(walkStart, pickup.point) }
  var dropoffWalkMeters: Double { Self.distanceMeters(drop.point, destination.point) }

  var pickupWalkMinutes: Int { max(1, Int((pickupWalkMeters / 81.0).rounded())) }
  var dropoffWalkMinutes: Int {
    dropoffWalkMeters < 25 ? 0 : max(1, Int((dropoffWalkMeters / 81.0).rounded()))
  }

  var duration: Int {
    if let estimatedDriveMinutes { return max(2, estimatedDriveMinutes) }
    let miles = straightLineMiles(pickup.point, drop.point) * 1.35
    return max(3, Int((miles / 14.0 * 60.0).rounded()))
  }

  var wait: Int {
    if mirroringLive, let arrival = liveArrival, phase == .approaching {
      return LiveClock.minutes(until: arrival, now: Date())
    }
    return vegas ? 8 : 4
  }

  var estimatedFareCents: Int {
    if !vegas { return 0 }
    if let matchedHistoricalFareCents, matchedHistoricalFareCents > 0 {
      return matchedHistoricalFareCents
    }
    let miles = estimatedMiles ?? max(1.0, straightLineMiles(pickup.point, drop.point) * 1.35)
    let subtotal = 12.0 + 1.50 * miles + 0.40 * Double(duration)
    return Int((subtotal * 1.03 * 100.0).rounded())
  }

  var fare: String {
    let cents = estimatedFareCents
    return cents == 0 ? "$0.00" : Fmt.money(cents)
  }

  var active: Bool {
    [.finding, .approaching, .ready, .boarding, .start, .travel, .soon, .arrived].contains(phase)
  }

  var remaining: Int {
    if mirroringLive, let arrival = liveArrival {
      return LiveClock.minutes(until: arrival, now: Date())
    }
    return max(1, duration - elapsed * duration / 40)
  }

  func time(_ minutes: Int) -> String {
    Fmt.time(startTime.addingTimeInterval(Double(minutes * 60)))
  }

  func applyRoute(points: [Coordinate], seconds: TimeInterval) {
    routePoints = points
    let meters = PathWalker(points: points).total
    if meters > 100 {
      estimatedMiles = meters / 1609.344
    }
    if seconds > 30 {
      estimatedDriveMinutes = max(2, Int((seconds / 60.0).rounded()))
    }
  }

  func choose(_ stop: RiderStop) {
    if mirroringLive {
      detachedFromLive = true
      clearLiveMirror()
    }
    if pickingOrigin {
      customOrigin = stop
    } else {
      destination = stop
      customOrigin = nil
    }
    pickupIndex = 0
    dropIndex = 0
    startTime = Date()
    pages = []
    seedTripFromHistory()
    go(.review)
  }

  func go(_ next: Phase, detachLive: Bool = false) {
    if detachLive && mirroringLive {
      detachedFromLive = true
      clearLiveMirror()
    }
    overlay = nil
    elapsed = 0
    if next != .pin { pinShortcut = nil }
    phase = next
    notice = next == .ready || next == .approaching
    if next == .home {
      rating = 0
      customOrigin = nil
      pickingOrigin = false
      pickupIndex = 0
      dropIndex = 0
      routePoints = []
      estimatedDriveMinutes = nil
      estimatedMiles = nil
      matchedHistoricalFareCents = nil
      matchedHistoricalRoute = nil
      activePlate = defaultPlate
    }
    if next == .travel { startTime = Date().addingTimeInterval(-Double(wait * 60)) }
    if next == .rating && !mirroringLive {
      let miles = estimatedMiles ?? max(0.4, straightLineMiles(pickup.point, drop.point) * 1.35)
      completed.insert(
        Ride(
          id: UUID().uuidString,
          startTime: startTime.addingTimeInterval(Double(wait * 60)),
          pickupTime: startTime.addingTimeInterval(Double(wait * 60)),
          endTime: startTime.addingTimeInterval(Double((wait + duration) * 60)),
          miles: miles,
          durationMinutes: Double(duration),
          amountCents: estimatedFareCents,
          plate: activePlate,
          vehicleName: "Zoox \(activePlate)",
          pickup: Place(name: pickup.name, lat: pickup.point.lat, lng: pickup.point.lng),
          dropoff: Place(name: drop.name, lat: drop.point.lat, lng: drop.point.lng),
          path: routePoints.count >= 2 ? routePoints : nil
        ),
        at: 0
      )
    }
  }

  func tick() {
    guard !mirroringLive, pages.isEmpty, !drawer, overlay == nil, !paused else { return }
    elapsed += 1
    switch phase {
    case .finding where elapsed >= 3: go(.approaching)
    case .approaching where elapsed >= 20: go(.ready)
    case .ready where elapsed >= 300: go(.canceled)
    case .boarding where elapsed >= 5: go(.start)
    case .start where elapsed >= 5: go(.travel)
    case .travel where elapsed >= 40: go(.soon)
    case .soon where elapsed >= 6: go(.arrived)
    case .arrived where elapsed >= 9: go(.ended)
    case .ended where elapsed >= 4: go(.rating)
    default: break
    }
  }

  // MARK: Private real-history helpers

  private func seedTripFromHistory() {
    routePoints = []
    estimatedDriveMinutes = nil
    estimatedMiles = nil
    matchedHistoricalFareCents = nil
    matchedHistoricalRoute = nil

    let destAreaId = ZooxZone.area(containing: destination.point)?.id
    if let cityPlate = realRides.first(where: { r in
      guard let c = r.pickup.coordinate else { return false }
      return destAreaId == nil || ZooxZone.area(containing: c)?.id == destAreaId
    })?.plate {
      activePlate = cityPlate.uppercased()
    } else {
      activePlate = defaultPlate
    }

    let matches = matchingHistoricalRides(for: destination)
    if let best = matches.first(where: { ride in
      guard let p = ride.pickup.coordinate else { return false }
      return Self.distanceMeters(p, pickup.point) < 350
    }) ?? matches.first {
      if let mins = Stats.rideMinutes(best)?.minutes, mins >= 2 {
        estimatedDriveMinutes = Int(mins.rounded())
      }
      if let mi = Stats.rideMiles(best)?.miles, mi > 0 {
        estimatedMiles = mi
      }
      if let cents = best.amountCents, cents > 0 {
        matchedHistoricalFareCents = cents
      }
      if let path = best.path, path.count >= 2,
         let first = path.first, Self.distanceMeters(first, pickup.point) < 350 {
        matchedHistoricalRoute = path
        routePoints = path
      }
    }
  }

  private func matchingHistoricalRides(for stop: RiderStop) -> [Ride] {
    realRides.filter { ride in
      if let c = ride.dropoff.coordinate, Self.distanceMeters(c, stop.point) < 300 {
        return true
      }
      return Stats.placeLabel(ride.dropoff).caseInsensitiveCompare(stop.name) == .orderedSame
    }
  }

  private func realPickupsNear(
    _ coord: Coordinate,
    inArea areaId: String? = nil,
    maxMeters: Double = 2000,
    limit: Int = 3
  ) -> [RiderStop] {
    var seen: [RiderStop] = []
    let scored: [(RiderStop, Double)] = realRides.compactMap { ride in
      guard let c = ride.pickup.coordinate else { return nil }
      if let areaId, ZooxZone.area(containing: c)?.id != areaId { return nil }
      let dist = Self.distanceMeters(coord, c)
      guard dist <= maxMeters else { return nil }
      return (RiderStop(Stats.placeLabel(ride.pickup), c.lat, c.lng, subtitle: ride.pickup.name), dist)
    }.sorted { $0.1 < $1.1 }

    for (stop, _) in scored {
      if !seen.contains(where: { Self.sameSpot($0.point, stop.point) }) {
        seen.append(stop)
        if seen.count >= limit { break }
      }
    }
    return seen
  }

  private func straightLineMiles(_ a: Coordinate, _ b: Coordinate) -> Double {
    Self.distanceMeters(a, b) / 1609.344
  }

  static func distanceMeters(_ a: Coordinate, _ b: Coordinate) -> Double {
    CLLocation(latitude: a.lat, longitude: a.lng)
      .distance(from: CLLocation(latitude: b.lat, longitude: b.lng))
  }

  private static func sameSpot(_ a: Coordinate, _ b: Coordinate) -> Bool {
    distanceMeters(a, b) < 80
  }
}

struct RiderMode: View {
  @Environment(\.dismiss) private var dismiss
  @Environment(RideStore.self) private var store
  @Environment(LiveRide.self) private var live
  @State private var ride = RiderSession()
  @State private var mapExpanded = false
  @GestureState(resetTransaction: Transaction(animation: .snappy)) private var slide: CGFloat = 0

  private func drawerDrag(width: CGFloat) -> some Gesture {
    DragGesture(minimumDistance: 8, coordinateSpace: .global)
      .updating($slide) { value, offset, _ in
        guard abs(value.translation.width) > abs(value.translation.height) else { return }
        offset = value.translation.width
      }
      .onEnded { value in
        let dx = value.translation.width
        guard abs(dx) > abs(value.translation.height) else { return }
        let travel = max(abs(dx), abs(value.predictedEndTranslation.width))
        guard travel > width * 0.32 else { return }
        withAnimation(.snappy) { ride.drawer = dx > 0 }
      }
  }

  private var canGoBack: Bool {
    ride.overlay != nil || [.pin, .review, .pickup, .drop].contains(ride.phase)
  }

  private var journeyBack: some Gesture {
    DragGesture(minimumDistance: 10).onEnded { value in
      guard value.translation.width > abs(value.translation.height),
            value.predictedEndTranslation.width > 85 else { return }
      withAnimation(.snappy) {
        if mapExpanded { mapExpanded = false }
        else if ride.overlay != nil { ride.overlay = nil }
        else if canGoBack {
          ride.go([.pickup, .drop].contains(ride.phase) ? .review : .home, detachLive: true)
        }
      }
    }
  }

  var body: some View {
    ZStack {
      home
        .allowsHitTesting(ride.pages.isEmpty)
        .accessibilityHidden(!ride.pages.isEmpty)
      ForEach(Array(ride.pages.enumerated()), id: \.offset) { index, page in
        let top = index == ride.pages.count - 1
        RiderPageLayer(back: {
          if ride.pages.last == page { ride.popPage() }
        }) {
          RiderPage(page: page) { dismiss() }
        }
          .allowsHitTesting(top)
          .accessibilityHidden(!top)
          .transition(.move(edge: page == .help && !ride.drawer ? .bottom : .trailing))
          .zIndex(Double(index + 1))
      }
    }
    .animation(.snappy, value: ride.pages)
    .environment(ride).buttonStyle(.plain).font(.rider(18)).foregroundStyle(Palette.ink).tint(
      Palette.accent
    )
    .onAppear {
      live.location.start(asking: false)
      ride.sync(store: store, live: live)
    }
    .onChange(of: ride.phase) { mapExpanded = false }
    .onChange(of: store.version) { ride.sync(store: store, live: live) }
    .onChange(of: live.trip) { ride.sync(store: store, live: live) }
    .onChange(of: live.vehicle) { ride.sync(store: store, live: live) }
    .onChange(of: live.ahead.count) { ride.sync(store: store, live: live) }
    .onChange(of: live.arrival) { ride.sync(store: store, live: live) }
    .onChange(of: live.location.coordinate) { ride.sync(store: store, live: live) }
    .task(id: ride.notice) {
      guard ride.notice else { return }
      do { try await Task.sleep(for: .seconds(4)) } catch { return }
      withAnimation { ride.notice = false }
    }
    .task(id: ride.phase) {
      guard !ride.mirroringLive, ride.active || ride.phase == .ended else { return }
      while !Task.isCancelled {
        do { try await Task.sleep(for: .seconds(1)) } catch { return }
        withAnimation(.easeInOut(duration: 0.35)) { ride.tick() }
      }
    }
  }

  private var home: some View {
    GeometryReader { geo in
      let width = max(1, geo.size.width - 56)
      let offset = min(width, max(0, (ride.drawer ? width : 0) + slide))
      let progress = offset / width
      ZStack(alignment: .leading) {
        if ride.drawer || offset > 0 {
          RiderDrawer().frame(width: width).transition(.identity)
            .simultaneousGesture(drawerDrag(width: width))
        }
        ZStack(alignment: .top) {
          if ride.phase == .home { RiderHome(insets: geo.safeAreaInsets, expanded: $mapExpanded) } else { RiderJourney() }
          if ride.notice && ride.overlay == nil {
            Button {
              ride.notice = false
            } label: {
              VStack(alignment: .leading) {
                Text(ride.phase == .ready ? "Your Zoox has arrived" : "Your Zoox is on the way")
                  .font(.rider(16, true))
                Text(
                  ride.phase == .ready
                    ? "Please meet robotaxi \(ride.activePlate) at the pickup point."
                    : "Meet the robotaxi at \(ride.pickup.name) in \(ride.wait) minutes."
                ).font(.rider(15))
              }.frame(maxWidth: .infinity, alignment: .leading).padding().background(
                .regularMaterial, in: RoundedRectangle(cornerRadius: 28))
            }.padding(.horizontal, 8)
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(Palette.canvas)
        .overlay {
          Color.black.opacity(0.4 * progress).ignoresSafeArea().allowsHitTesting(false)
        }
        .mask {
          RoundedRectangle(cornerRadius: 40 * progress).padding(.vertical, 104 * progress - 100)
        }
        .offset(x: offset).allowsHitTesting(!ride.drawer)
        .accessibilityHidden(ride.drawer)
        if ride.drawer {
          Color.clear.frame(width: 56).contentShape(Rectangle())
            .onTapGesture { ride.drawer = false }
            .gesture(drawerDrag(width: width))
            .frame(maxWidth: .infinity, alignment: .trailing)
        } else if ride.phase == .home && !mapExpanded {
          Color.clear.frame(width: 28).contentShape(Rectangle())
            .gesture(drawerDrag(width: width))
        } else if mapExpanded || canGoBack {
          Color.clear.frame(width: 28).contentShape(Rectangle()).gesture(journeyBack)
        }
      }
      .animation(.snappy, value: ride.drawer)
    }
    .background(Palette.canvas.ignoresSafeArea())
  }
}

/// Keep the preceding page mounted so an edge drag reveals its original scroll position.
struct RiderPageLayer<Content: View>: View {
  @GestureState(resetTransaction: Transaction(animation: .snappy)) private var drag: CGFloat = 0
  let back: () -> Void
  @ViewBuilder var content: Content

  var body: some View {
    GeometryReader { geo in
      content
        .overlay(alignment: .leading) {
          Color.clear.frame(width: 24).contentShape(Rectangle())
            .gesture(backDrag(width: geo.size.width))
        }
        .shadow(color: .black.opacity(drag > 0 ? 0.12 : 0), radius: 12, x: -4)
        .offset(x: drag)
        .accessibilityAction(.escape) { back() }
    }
  }

  private func backDrag(width: CGFloat) -> some Gesture {
    DragGesture(minimumDistance: 8, coordinateSpace: .global)
      .updating($drag) { value, offset, _ in
        guard value.translation.width > abs(value.translation.height) else { return }
        offset = min(width, value.translation.width)
      }
      .onEnded { value in
        guard value.translation.width > abs(value.translation.height),
              max(value.translation.width, value.predictedEndTranslation.width) > width * 0.35 else { return }
        back()
      }
  }
}
