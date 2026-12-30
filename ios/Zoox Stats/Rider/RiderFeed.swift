import SwiftUI

struct RiderPhoto: View {
  let name: String
  var ratio: CGFloat = 16 / 9
  var body: some View {
    Color.clear.aspectRatio(ratio, contentMode: .fit).overlay(
      alignment: name == "Cast" ? .top : .center
    ) {
      Image("Rider" + name).renderingMode(.original).resizable().scaledToFill()
    }.clipShape(RoundedRectangle(cornerRadius: 32)).accessibilityHidden(true)
  }
}
struct RiderFeed: View {
  @Environment(RiderSession.self) var ride
  var manual = false
  var body: some View {
    VStack(spacing: 16) {
      if !manual {
        Button {
          ride.choose(.init("The Ferry Building", 37.7955, -122.3937))
        } label: {
          card(
            "Skyline", "The Ferry Building",
            "The bay’s gateway to San Francisco, built in 1898, includes ferry terminals, a food hall, and an iconic clock tower."
          )
        }
      }
      card(
        "Cast", "Stream your music with ZooxCast",
        "Your ride, your playlist. Pair your phone with your Zoox using Bluetooth and you’ll auto-connect every time you ride."
      )
      card(
        "Find", "Find My Zoox",
        "Looking for your Zoox at a busy location? Tap “Chime” and your Zoox will light up and play sounds based on your chosen theme."
      )
      HStack(alignment: .top, spacing: 16) {
        card(
          "Call", "Emergency Call Button",
          "Need help? Press the button above your head to call Zoox Support.", small: true)
        card(
          "Handle", "Emergency Door Handle",
          "To open the doors, pull the Emergency Door Handle and push out on the adjacent door.",
          small: true)
      }.fixedSize(horizontal: false, vertical: true)
      VStack(alignment: .leading, spacing: 16) {
        Text("Rules of the road").font(.rider(18, true))
        ForEach(
          [
            "Up to 4 riders at a time", "No smoking or vaping, please",
            "Riders must be at least 6 years old",
          ], id: \.self
        ) { line in
          HStack(spacing: 18) {
            Circle().frame(width: 12, height: 12)
            Text(line)
          }.padding(.leading, 6).font(.rider(16)).foregroundStyle(Palette.zooxDim)
        }
      }.padding(16).padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading)
        .riderTile(Palette.card, 34)
      card(
        "Family", "Riding with children",
        "Kids age 6 and up can accompany the adult that requests the ride. Children under 4'9\" should use a booster seat."
      )
      if manual {
        Link(
          "Read the full Zoox rider manual",
          destination: URL(
            string: "https://zoox.com/common/files/global-202612-3-zoox-rider-manual.pdf")!
        ).underline()
      }
    }.multilineTextAlignment(.leading)
  }
  func card(_ image: String, _ heading: String, _ detail: String, small: Bool = false) -> some View
  {
    VStack(alignment: .leading, spacing: 0) {
      RiderPhoto(name: image, ratio: small ? 0.99 : 16 / 9).padding(4)
      VStack(alignment: .leading, spacing: 7) {
        Text(heading).font(.rider(18, true))
        Text(detail).font(.rider(14)).lineSpacing(3).foregroundStyle(Palette.zooxDim)
        if image == "Family" && !manual {
          Button("Learn more") { ride.pages.append(.manual) }.font(.rider(16, true)).frame(
            maxWidth: .infinity, minHeight: 48
          ).overlay(RoundedRectangle(cornerRadius: 16).stroke(Palette.zooxDim, lineWidth: 2))
            .padding(.top, 18)
        }
      }.padding(.horizontal, 16).padding(.top, 9).padding(.bottom, 22)
    }.frame(maxWidth: .infinity, maxHeight: small ? .infinity : nil, alignment: .topLeading)
      .riderTile(Palette.card, 34)
  }
}

struct RiderCapacity: View {
  var body: some View {
    RiderPhoto(name: "Cabin", ratio: 1.67)
    item("person.fill", "4 passengers can ride", "Riders must be age 6 or older.")
    item(
      "suitcase.fill", "Luggage",
      "You can store luggage or other belongings on the floor of your Zoox. There is enough room to store at least one piece of luggage for each rider. You can also place small items on unused seats.\n\nPlace luggage so it remains stationary during your ride. Do not stack your luggage or other belongings. For your safety, luggage and objects should be placed so they are no more than 28 inches in height from the floor."
    )
  }
  func item(_ icon: String, _ heading: String, _ detail: String) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Image(systemName: icon).foregroundStyle(Palette.zooxDim).frame(width: 44, height: 44)
          .riderTile(Palette.soft, 12)
        Text(heading).font(.rider(18, true))
      }
      Text(detail).font(.rider(14)).lineSpacing(3).foregroundStyle(Palette.zooxDim)
    }
  }
}
