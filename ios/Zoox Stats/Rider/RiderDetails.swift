import SwiftUI

struct RiderTimeline: View {
  @Environment(RiderSession.self) var ride
  let edit: Bool
  var body: some View {
    let riding = ride.phase == .travel || ride.phase == .soon
    let pickWalk = ride.pickupWalkMinutes
    let dropWalk = ride.dropoffWalkMinutes
    VStack(spacing: 0) {
      VStack(spacing: 0) {
        stop(edit ? "Current location" : "Starting point", nil, 0)
        segment(
          pickWalk >= 3 ? "walk to pickup" : "\(pickWalk) min walk to pickup",
          true,
          warnMinutes: pickWalk >= 3 ? pickWalk : nil
        )
        stop(ride.pickup.name, ride.wait, 1)
        segment(riding ? "\(ride.remaining) min remaining" : "\(ride.duration) min ride", false)
        stop(ride.drop.name, ride.wait + ride.duration, 2)
        if dropWalk > 0 {
          segment(
            dropWalk >= 3 ? "walk from drop-off" : "\(dropWalk) min walk from drop-off",
            true,
            warnMinutes: dropWalk >= 3 ? dropWalk : nil
          )
        }
        stop(
          ride.destination.name,
          ride.wait + ride.duration + dropWalk,
          3
        )
      }.padding(.vertical, 4)
      Divider().padding(.vertical, 12)
      HStack {
        if edit {
          RiderPaymentButton {
            HStack(spacing: 6) {
              RiderBrand(card: ride.selectedCard)
              Text(ride.wallet)
              Image(systemName: "chevron.down")
            }
          }
        } else {
          Text(ride.vegas ? "Estimated price" : "Free ride")
        }
        Spacer()
        Button {
          ride.pages.append(.pricing)
        } label: {
          Label(ride.fare, systemImage: "info.square").font(.rider(18, true))
        }
      }
    }
  }
  func stop(_ name: String, _ minutes: Int?, _ index: Int) -> some View {
    Button {
      switch index {
      case 1: ride.go(.pickup)
      case 2: ride.go(.drop)
      default:
        ride.pickingOrigin = index == 0
        ride.pages.append(.search)
      }
    } label: {
      HStack(spacing: 10) {
        Group {
          if index == 3 {
            Image(systemName: "flag.fill").font(.system(size: 12)).foregroundStyle(Palette.onInk)
              .frame(width: 23, height: 23).background(Palette.ink, in: Circle())
          } else {
            Circle().fill(index == 0 && edit ? Color.blue : Palette.ink).frame(
              width: 12, height: 12)
          }
        }.frame(width: 24)
        Text(name).font(.rider(18)).lineLimit(2).minimumScaleFactor(0.78).multilineTextAlignment(
          .leading)
        Spacer(minLength: 0)
        if let minutes {
          Text(ride.time(minutes)).font(.rider(14)).foregroundStyle(Palette.zooxDim).fixedSize()
        }
        if edit { Image(systemName: "chevron.right").foregroundStyle(Palette.zooxDim) }
      }.frame(minHeight: 30).contentShape(Rectangle())
    }.disabled(!edit).opacity(
      !edit && (index == 0 || (index == 1 && ride.phase == .travel)) ? 0.45 : 1)
  }
  func segment(_ title: String, _ walk: Bool, warnMinutes: Int? = nil) -> some View {
    HStack(spacing: 10) {
      ZStack {
        if walk {
          VStack(spacing: 3) {
            ForEach(0..<8, id: \.self) { _ in Circle().frame(width: 3, height: 3) }
          }.frame(height: 30)
          Image(systemName: "figure.walk").background(
            ride.overlay == nil ? Palette.canvas : Color(light: 0xCFE8E1, dark: 0x282725))
        } else {
          Rectangle().frame(width: 3, height: 46).frame(height: 30)
        }
      }.frame(width: 24, height: 30)
      if let warnMinutes {
        Label("\(warnMinutes) min", systemImage: "exclamationmark.triangle").font(.rider(14, true))
          .foregroundStyle(Color.brown).padding(4).riderTile(Color.yellow.opacity(0.3), 8)
      }
      Text(title).font(.rider(14, !edit)).foregroundStyle(Palette.zooxDim)
      Spacer()
    }
  }
}
struct RiderOverlay: View {
  @Environment(RiderSession.self) var ride
  let overlay: RiderSession.Overlay
  var title: String {
    switch overlay {
    case .walking: ride.phase == .approaching ? ride.pickup.name : ride.destination.name
    case .theme: "Set theme"
    case .cast: "ZooxCast"
    case .details: "Trip details"
    case .capacity: "Riders and luggage"
    }
  }
  var body: some View {
    HStack {
      Text(title).font(.rider(24))
      Spacer()
      Button {
        ride.overlay = nil
      } label: {
        Image(systemName: "xmark").font(.system(size: 24)).frame(width: 44, height: 44)
      }.accessibilityLabel("Close")
    }
    switch overlay {
    case .details:
      RiderTimeline(edit: false)
      if !ride.mirroringLive, [.finding, .approaching, .ready].contains(ride.phase) {
        Button {
          ride.go(.canceled)
        } label: {
          Label("Cancel ride", systemImage: "xmark").font(.rider(16, true)).foregroundStyle(
            Palette.accent
          ).padding(.horizontal, 20).frame(height: 48).overlay(
            RoundedRectangle(cornerRadius: 16).stroke(Palette.zooxDim, lineWidth: 2))
        }.frame(maxWidth: .infinity)
      }
    case .walking:
      let meters = ride.phase == .approaching ? ride.pickupWalkMeters : max(30, ride.dropoffWalkMeters)
      let mins = max(1, Int((meters / 81.0).rounded()))
      let miles = meters / 1609.344
      let totalFeet = max(60, Int((meters * 3.28084).rounded()))
      let legA = max(25, Int(Double(totalFeet) * 0.45))
      let legB = max(25, totalFeet - legA)
      Label(
        String(format: "%d min | %.1f mi", mins, max(0.1, miles)),
        systemImage: "figure.walk"
      ).foregroundStyle(Palette.zooxDim)
      let steps = [
        ("arrow.up", "\(legA) ft", "Head toward \(title)."),
        ("arrow.turn.up.right", "\(legB) ft", "Continue to the marked pickup/drop-off spot."),
        ("flag.fill", "", "Arrive at \(title)"),
      ]
      ForEach(Array(steps.enumerated()), id: \.offset) { _, step in
        Divider()
        HStack(spacing: 16) {
          VStack {
            Image(systemName: step.0)
            Text(step.1).font(.rider(12, true))
          }.frame(width: 56, height: 56).riderTile(Palette.fill)
          Text(step.2).font(.rider(16, true))
        }.padding(.vertical, 8)
      }
    case .theme:
      ForEach(["Violet", "Ocean", "Mint"], id: \.self) { name in
        Button {
          ride.theme = name
          ride.overlay = nil
        } label: {
          HStack {
            Circle().fill(name == "Violet" ? Color.purple : name == "Ocean" ? Color.blue : .mint)
              .frame(width: 30, height: 30)
            Text(name)
            Spacer()
            if ride.theme == name { Image(systemName: "checkmark") }
          }.frame(height: 48)
        }
      }
    case .cast:
      Text("Audio casting is unavailable in this preview.").foregroundStyle(Palette.zooxDim)
    case .capacity: RiderCapacity()
    }
  }
}
