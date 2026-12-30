import SwiftUI

struct RiderHelp: View {
  @Environment(RiderSession.self) private var ride
  @State private var preview = false
  var body: some View {
    Text("Contact support").font(.rider(24, true)).padding(.bottom, 14)
    HStack(spacing: 12) {
      SupportButton(channel: .call)
      SupportButton(channel: .chat)
    }
    section("Information", "info.square.fill")
    row("Service hours", .serviceHours)
    Divider()
    row("FAQs", url: "https://zoox.com/support")
    Divider()
    row("Rider manual", .manual)
    Divider()
    row("Accessibility", .access)
    section("Feedback", "text.bubble.fill")
    row("Share your feedback", external: true)
    section("Legal", "doc.fill")
    row("Terms of service", url: "https://zoox.com/terms")
    Divider()
    row("Privacy policy", url: "https://zoox.com/privacy")
    Divider()
    row("Software licenses")
    Divider()
    row("Ride preview", .preview)
      .alert("Zoox preview", isPresented: $preview) {
        Button("OK") {}
      } message: {
        Text("This feature isn’t available in the simulation.")
      }
  }
  func section(_ title: String, _ icon: String) -> some View {
    Label(title, systemImage: icon).font(.rider(24)).padding(.top, 32).padding(.bottom, 16)
  }
  func row(
    _ title: String, _ target: RiderSession.Page? = nil, url: String? = nil, external: Bool = false
  ) -> some View {
    let label = HStack {
      Text(title)
      Spacer()
      Image(systemName: external ? "arrow.up.forward.square" : "chevron.right").foregroundStyle(
        Palette.zooxDim)
    }.frame(minHeight: 72).contentShape(Rectangle())
    return Group {
      if let url, let link = URL(string: url) {
        Link(destination: link) { label }
      } else if let target {
        Button { ride.pages.append(target) } label: { label }
      } else {
        Button { preview = true } label: { label }
      }
    }
  }
}

private enum SupportChannel: String {
  case call = "Call us"
  case chat = "Chat with us"

  var icon: String { self == .call ? "phone.fill" : "bubble.left.fill" }
  var question: String { self == .call ? "Call Zoox support?" : "Chat with Zoox support?" }
  var action: String { self == .call ? "Call" : "Start chat" }
}

private struct SupportButton: View {
  let channel: SupportChannel
  @State private var showing = false

  var body: some View {
    Button { showing = true } label: {
      VStack {
        Image(systemName: channel.icon).font(.title3)
        Text(channel.rawValue).font(.rider(16, true))
      }.frame(maxWidth: .infinity, minHeight: 72).riderTile()
    }
    .bottomPanel(isPresented: $showing, style: .confirmation) {
      SupportConfirmation(channel: channel)
    }
  }
}

private struct SupportConfirmation: View {
  private static let phoneNumber = "1-888-477-5055"
  let channel: SupportChannel
  @Environment(\.closePanel) private var close
  @Environment(\.openURL) private var openURL
  @State private var callUnavailable = false

  private func confirm() {
    guard channel == .call else { close(); return }
    guard let url = URL(string: "tel:+\(Self.phoneNumber.filter(\.isNumber))") else {
      callUnavailable = true
      return
    }
    openURL(url) { accepted in
      if accepted { close() } else { callUnavailable = true }
    }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Image(systemName: channel.icon).font(.system(size: 40))
        .frame(width: 80, height: 80).riderTile(Palette.card, 28)
        .frame(maxWidth: .infinity).padding(.bottom, 12).accessibilityHidden(true)
      Text(channel.question).font(.rider(24)).accessibilityAddTraits(.isHeader)
      if channel == .call {
        Text("This will start a real call to \(Self.phoneNumber).")
          .font(.rider(16)).foregroundStyle(Palette.zooxDim)
          .textSelection(.enabled)
      }
      Button(action: confirm) {
        Text(channel.action).font(.rider(18, true))
          .frame(maxWidth: .infinity, minHeight: 56)
          .foregroundStyle(Palette.canvas).riderTile(Palette.ink, 21)
      }
      Button { close() } label: {
        Text("Cancel").font(.rider(18, true))
          .frame(maxWidth: .infinity, minHeight: 56)
          .overlay(RoundedRectangle(cornerRadius: 21).strokeBorder(Palette.ink.opacity(0.5), lineWidth: 2))
          .contentShape(.rect)
      }
    }
    .padding(.horizontal, 20).padding(.top, 28).padding(.bottom, 12)
    .foregroundStyle(Palette.ink).buttonStyle(.plain)
    .alert("Couldn’t open the phone app", isPresented: $callUnavailable) {
      Button("OK") {}
    } message: {
      Text("You can call Zoox support at \(Self.phoneNumber) from another phone.")
    }
    .background {
      GeometryReader { geo in
        Color.clear.preference(key: PanelSummaryHeight.self, value: geo.size.height)
      }
    }
  }
}

struct RiderProviders: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 26) {
      Text(
        "Contact the following local providers to request a Wheelchair-accessible vehicle (WAV).")
      city(
        "Las Vegas",
        [
          ("Nellis Cab", "(702) 248-1111"), ("Deluxe Cab", "(702) 568-7700"),
          ("Western Cab Co.", "(702) 736-8000"),
        ])
      city(
        "San Francisco",
        [
          ("Yellow Cab", "(415) 301-6383"), ("San Francisco Taxicab", "(415) 870-2388"),
          ("Flywheel Taxi", "(415) 970-1300"),
        ]
      ).padding(.top, 26)
      city("Austin", [("zTrip", "(512) 434-7720"), ("ATX Co-op Taxi", "(512) 496-2380")]).padding(
        .top, 26)
      Text(
        "Please note that Zoox is not affiliated with these third party WAV service providers. Please contact the service provider for fares and availability."
      )
    }.font(.rider(17)).foregroundStyle(Palette.zooxDim).lineSpacing(3)
  }
  func city(_ title: String, _ providers: [(String, String)]) -> some View {
    VStack(alignment: .leading, spacing: 26) {
      Text(title).font(.rider(19)).foregroundStyle(Palette.ink)
      ForEach(providers, id: \.0) { provider in
        VStack(alignment: .leading, spacing: 2) {
          Text(provider.0)
          Text(provider.1).underline().textSelection(.enabled)
        }
      }
    }
  }
}

struct RiderServiceHours: View {
  static func available(at date: Date) -> Bool {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
    let hour = calendar.component(.hour, from: date)
    return hour >= 6 || hour < 2
  }

  var body: some View {
    TimelineView(.everyMinute) { context in
      let available = Self.available(at: context.date)
      ViewThatFits(in: .horizontal) {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          city.fixedSize()
          Spacer(minLength: 0)
          status(available).fixedSize()
        }
        VStack(alignment: .leading, spacing: 16) {
          city
          status(available)
        }
      }
    }
  }

  private var city: some View {
    VStack(alignment: .leading, spacing: 9) {
      Text("San Francisco").font(.rider(18))
      Text("Monday - Sunday").font(.rider(14)).foregroundStyle(Palette.zooxDim)
    }
  }

  private func status(_ available: Bool) -> some View {
    VStack(alignment: .trailing, spacing: 9) {
      HStack(spacing: 4) {
        Image(systemName: available ? "checkmark.circle" : "pause.circle").font(.system(size: 19))
        Text(available ? "Rides available" : "Rides unavailable")
      }.foregroundStyle(available ? Palette.accent : Palette.zooxDim)
      Text("6:00 AM - 2:00 AM").foregroundStyle(Palette.zooxDim)
    }.font(.rider(14))
  }
}
