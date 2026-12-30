import SwiftUI

struct RiderJourney: View {
  @Environment(RiderSession.self) var ride
  @State private var measured: CGFloat = 340
  @State private var modalHeight: CGFloat = 340
  var phase: RiderSession.Phase { ride.phase }
  var body: some View {
    GeometryReader { g in
      ZStack(alignment: .bottom) {
        VStack(spacing: 0) {
          RiderMap()
            .padding(.bottom, phase == .canceled ? 0 : -34)
            .ignoresSafeArea(edges: phase == .canceled ? .all : .top)
            .overlay(alignment: .top) {
              RiderBar().padding(.horizontal, 20).padding(.top, 6)
            }
          if phase != .canceled { panel(g.size.height, modal: false) }
        }
        if ride.overlay != nil || phase == .canceled {
          Color.black.opacity(0.42).ignoresSafeArea().onTapGesture { ride.overlay = nil }
          panel(g.size.height, modal: true).transition(.move(edge: .bottom))
        }
      }.animation(.snappy, value: ride.overlay).animation(.snappy, value: phase)
    }
    .task(id: ride.chime) {
      if ride.chime {
        try? await Task.sleep(for: .seconds(2))
        ride.chime = false
      }
    }
  }
  func panel(_ available: CGFloat, modal: Bool) -> some View {
    return ScrollView {
      contents(modal: modal).onGeometryChange(for: CGFloat.self) {
        $0.size.height
      } action: {
        if modal { modalHeight = $0 } else { measured = $0 }
      }
    }.scrollBounceBehavior(.basedOnSize)
      .frame(height: min(modal ? modalHeight : measured, modal ? available : available * 0.78))
      .background(
        UnevenRoundedRectangle(topLeadingRadius: 34, topTrailingRadius: 34).fill(
          modal ? Color(light: 0xCFE8E1, dark: 0x282725) : Palette.canvas
        ).ignoresSafeArea(edges: .bottom).padding(.bottom, -45).shadow(
          color: .black.opacity(0.13), radius: 10)
      )
  }
  func contents(modal: Bool) -> some View {
    VStack(alignment: .leading, spacing: 22) {
      if modal, let overlay = ride.overlay {
        RiderOverlay(overlay: overlay)
      } else {
        switch phase {
        case .pin: back(ride.pinShortcut.map { "Set " + $0.rawValue } ?? "Set on map", .home)
        case .pickup, .drop: selector
        case .review:
          HStack {
            back("Your trip", .home)
            Spacer()
            Button {
              ride.overlay = .capacity
            } label: {
              Label("4 max", systemImage: "person.2.fill").font(.rider(16)).padding(8).riderTile()
            }
          }
          RiderTimeline(edit: true)
          Button("Request ride") {
            ride.startTime = Date()
            ride.go(.finding)
          }.riderCTA()
        case .canceled:
          Image(systemName: "exclamationmark.square").font(.system(size: 84)).frame(
            maxWidth: .infinity
          ).padding(.bottom, 10)
          Text("Your ride was canceled").font(.rider(24))
          Text("Sorry, your Zoox had to move from the pickup point. You won't be charged a fee.")
            .foregroundStyle(Palette.zooxDim)
          Button("OK") { ride.go(.home) }.riderCTA()
        case .rating, .arrived: arrival
        default: status
        }
      }
    }.font(.rider(16)).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20)
      .padding(.top, 25).padding(.bottom, 20)
  }
  func back(_ title: String, _ next: RiderSession.Phase) -> some View {
    HStack(spacing: 14) {
      Button {
        ride.go(next, detachLive: true)
      } label: {
        Image(systemName: "chevron.left").frame(width: 30, height: 40)
      }.accessibilityLabel("Back")
      Text(title)
    }.font(.rider(24))
  }
  @ViewBuilder var selector: some View {
    @Bindable var r = ride
    let first = phase == .pickup
    let choices = first ? ride.pickups : ride.drops
    let selection = first ? $r.pickupIndex : $r.dropIndex
    back(first ? "Select pickup spot" : "Select drop-off spot", .review)
    Text(
      first
        ? "Here are the closest pickup spots near you."
        : "Closest drop-off spots near your destination."
    ).foregroundStyle(Palette.zooxDim)
    HStack {
      if choices.count > 1 {
        Button {
          selection.wrappedValue -= 1
        } label: {
          Image(systemName: "chevron.left").frame(width: 40, height: 50)
        }.disabled(selection.wrappedValue == 0)
      }
      VStack(spacing: 10) {
        if choices.count > 1 {
          Text("\(first ? "Pickup":"Drop-off") \(selection.wrappedValue+1)").foregroundStyle(
            Palette.zooxDim
          ).font(.rider(14))
        }
        Text(choices[selection.wrappedValue].name).font(.rider(18)).multilineTextAlignment(.center)
        if choices.count > 1 {
          HStack {
            ForEach(choices.indices, id: \.self) { i in
              Circle().fill(i == selection.wrappedValue ? Palette.accent : Palette.hairline).frame(
                width: 6, height: 6)
            }
          }
        }
      }.frame(maxWidth: .infinity)
      if choices.count > 1 {
        Button {
          selection.wrappedValue += 1
        } label: {
          Image(systemName: "chevron.right").frame(width: 40, height: 50)
        }.disabled(selection.wrappedValue >= choices.count - 1)
      }
    }.padding(15).frame(minHeight: 72).riderTile(Palette.card, 24)
      .gesture(
        DragGesture(minimumDistance: 30).onEnded { v in
          selection.wrappedValue = min(
            choices.count - 1, max(0, selection.wrappedValue + (v.translation.width < 0 ? 1 : -1)))
        })
    Button(first ? "Select pickup" : "Select drop-off") { ride.go(.review) }.riderCTA()
  }
  @ViewBuilder var status: some View {
    let ready = phase == .ready
    let car = ready || phase == .approaching || phase == .boarding
    TimelineView(.periodic(from: .now, by: 1)) { context in
      let liveWait = ride.liveArrival.map { LiveClock.minutes(until: $0, now: context.date) } ?? ride.wait
      let liveRem = ride.liveArrival.map { LiveClock.minutes(until: $0, now: context.date) } ?? ride.remaining
      let arrivalClock = ride.liveArrival.map { Fmt.time(max($0, context.date)) } ?? ride.time(ride.wait + ride.duration)
      HStack(spacing: 12) {
        VStack(alignment: .leading, spacing: 12) {
          if ride.mirroringLive && !ride.liveIsDemo {
            HStack(spacing: 6) {
              Circle().fill(Palette.accent).frame(width: 7, height: 7)
              Text("LIVE").font(.rider(12, true)).tracking(1.2).foregroundStyle(Palette.accent)
            }
          }
          Group {
            switch phase {
            case .approaching: Text("See you in \(Text("\(liveWait) min").font(.rider(24, true)))")
            case .travel: Text("Arriving in \(Text("\(liveRem) min").font(.rider(24, true)))")
            case .finding: Text("Finding your Zoox…")
            case .soon where ride.liveIsPullingOver: Text("Finding a spot to pull over")
            default: Text(phase.rawValue)
            }
          }.font(.rider(24)).minimumScaleFactor(0.83)
          Group {
            switch phase {
            case .ready:
              if ride.mirroringLive {
                Text("Check the license plate number before you get in.")
              } else {
                Text(
                  "Check the license plate number before you get in. Leaving in \(Text("\((300 - ride.elapsed) / 60)m \((300 - ride.elapsed) % 60)s").font(.rider(16, true)))"
                )
              }
            case .approaching: Text("Your Zoox will wait at pickup for **2 min**.")
            case .boarding: Text("Use the touchscreen inside your Zoox to continue.")
            case .start: Text("Use the touchscreen to start your ride.")
            case .travel, .soon:
              Text(
                "Getting to your stop at \(Text(arrivalClock).font(.rider(16, true)))"
              )
            case .ended: Text("Don’t forget your belongings as you exit.")
            case .finding:
              if ride.mirroringLive {
                ProgressView()
              } else {
                ProgressView(value: Double(ride.elapsed + 1), total: 3)
              }
            default: EmptyView()
            }
          }.foregroundStyle(Palette.zooxDim)
        }.frame(maxWidth: .infinity, alignment: .leading)
        if car {
          VStack(spacing: 12) {
            ZooxVehicleImage().frame(width: 110).shadow(
              color: ready ? themeColor : .clear, radius: ride.chime ? 20 : 5)
            Text(ride.activePlate).tracking(2).font(.rider(18, true)).lineLimit(1).minimumScaleFactor(0.7).padding(6).overlay(
              RoundedRectangle(cornerRadius: 9).stroke(Palette.hairline))
          }.padding(.trailing, 12)
        }
      }
    }
    HStack(spacing: 16) {
      if ready || phase == .approaching || phase == .finding {
        Button {
          if ready {
            Haptic.soft()
            ride.chime = true
          } else {
            ride.overlay = .theme
          }
        } label: {
          HStack(spacing: 5) {
            Image(systemName: ready ? "megaphone.fill" : "car.front.waves.up.fill").foregroundStyle(
              .white
            ).frame(width: 32, height: 32).background(themeColor, in: Circle())
            Text(ready ? (ride.chime ? "Chiming…" : "Chime") : "Set theme")
          }
        }
      }
      if [.travel, .soon, .ended].contains(phase) {
        Button {
          ride.overlay = .cast
        } label: {
          Label("ZooxCast", systemImage: "music.note")
        }
      }
      if phase != .soon && phase != .ended {
        Button {
          ride.overlay = .details
        } label: {
          Label("Trip details", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
        }
      }
    }.buttonStyle(RiderPill()).frame(maxWidth: .infinity)
    if ready && !ride.mirroringLive { Button("Open doors") { ride.go(.boarding) }.riderCTA() }
  }
  var themeColor: Color { ride.theme == "Violet" ? .purple : ride.theme == "Ocean" ? .blue : .mint }
  @ViewBuilder var arrival: some View {
    if phase == .rating {
      VStack(spacing: 16) {
        Text("Thanks for riding!").font(.rider(24))
        Text("Rate your trip").font(.rider(14))
        HStack(spacing: 0) {
          ForEach(1...5, id: \.self) { n in
            Button {
              ride.rating = n
              Haptic.tick()
            } label: {
              Image(systemName: n <= ride.rating ? "star.fill" : "star").font(.system(size: 32))
                .foregroundStyle(n <= ride.rating ? Palette.accent : Palette.zooxDim).frame(
                  maxWidth: .infinity, minHeight: 44)
            }.accessibilityLabel("\(n) stars")
          }
        }
      }.padding(22).riderTile(Palette.card, 22)
    } else {
      Text("We've arrived!").font(.rider(24))
      Text("You can complete your trip by walking to your destination from here.").foregroundStyle(
        Palette.zooxDim)
    }
    Button {
      ride.overlay = .walking
    } label: {
      HStack(spacing: 16) {
        Image(systemName: "figure.walk").foregroundStyle(Palette.accent).font(.title)
        VStack(alignment: .leading, spacing: 6) {
          Text("Walking directions to").font(.rider(14))
          Text(ride.destination.name).font(.rider(18))
        }
        Spacer()
        Image(systemName: "chevron.right")
      }.padding(20).riderTile(Palette.card, 22)
    }
    if phase == .rating {
      Button("End trip") { ride.go(.home) }.font(.rider(18, true)).foregroundStyle(Palette.accent)
        .frame(maxWidth: .infinity, minHeight: 55).overlay(
          RoundedRectangle(cornerRadius: 20).stroke(Palette.zooxDim, lineWidth: 2))
    }
  }
}
private struct RiderPill: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.font(.rider(16, true)).lineLimit(1).minimumScaleFactor(0.75).padding(
      .horizontal, 10
    ).frame(maxWidth: 175, minHeight: 48).riderTile(Palette.button, 19).scaleEffect(
      configuration.isPressed ? 0.96 : 1)
  }
}
