import SwiftUI

// Only masked display data lives in the preview session.
struct RiderCard: Identifiable {
  let id = UUID()
  let brand: String
  let suffix: String
  let month: Int
  let year: String
  var label: String { "•••• " + suffix }
  var expiry: String { "\(month)/\(year)" }
  static let sample = RiderCard(brand: "VISA", suffix: "8582", month: 2, year: "32")
}

struct RiderPaymentButton<Content: View>: View {
  @Environment(RiderSession.self) var ride
  @State private var showing = false
  @ViewBuilder var content: () -> Content

  var body: some View {
    Button { showing = true } label: { content() }
      .disabled(ride.active).opacity(ride.active ? 0.45 : 1)
      .bottomPanel(isPresented: $showing, style: .compact) {
        RiderPayments().environment(ride)
      }
  }
}

private struct RiderPayments: View {
  enum Screen { case methods, add, manage(RiderCard) }
  @Environment(RiderSession.self) private var ride
  @Environment(\.closePanel) private var close
  @State private var screen = Screen.methods
  @State private var editing = false

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      switch screen {
      case .methods:
        methods
      case .add:
        back
        NewRiderCard { card in
          ride.cards.insert(card, at: 0)
          ride.selectedCardID = card.id
          screen = .methods
        }
      case .manage(let card):
        back
        manage(card)
      }
    }
    .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 14)
    .frame(maxWidth: .infinity, alignment: .leading)
    .font(.rider(14)).foregroundStyle(Palette.ink).buttonStyle(.plain)
    .background {
      GeometryReader { geo in
        Color.clear.preference(key: PanelSummaryHeight.self, value: geo.size.height)
      }
    }
    .onChange(of: ride.active) { if ride.active { close() } }
  }

  private var back: some View {
    Button { screen = .methods } label: {
      Image(systemName: "chevron.left").font(.system(size: 16, weight: .semibold))
        .frame(width: 44, height: 44)
    }.padding(.leading, -14).accessibilityLabel("Back")
  }

  @ViewBuilder private var methods: some View {
    HStack {
      Button { close() } label: {
        Image(systemName: "xmark").font(.system(size: 16, weight: .semibold))
          .frame(width: 44, height: 44)
      }.padding(.leading, -14).accessibilityLabel("Close")
      Spacer()
      if !ride.cards.isEmpty {
        Button(editing ? "Done" : "Edit") { editing.toggle() }
          .font(.rider(14, true)).frame(minHeight: 44)
      }
    }
    Text("Payment methods").font(.rider(20, true)).padding(.top, 4)
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 11) {
        tile(nil, add: true)
        tile(nil)
        ForEach(ride.cards) { card in tile(card) }
      }.padding(.top, 25).padding(.bottom, 4).padding(.trailing, 10)
    }
    .scrollBounceBehavior(.basedOnSize)
    .scrollClipDisabled()
  }

  private func tile(_ card: RiderCard?, add: Bool = false) -> some View {
    let selected = !editing && !add && ride.selectedCardID == card?.id
    let editable = editing && card != nil
    let label = add ? "+ Add" : card?.label ?? "Apple Pay"
    return Button {
      if editing, let card {
        screen = .manage(card)
      } else if add {
        screen = .add
      } else {
        ride.selectedCardID = card?.id
        close()
      }
    } label: {
      VStack(alignment: .leading, spacing: 7) {
        Group {
          if add {
            Image(systemName: "plus").font(.system(size: 20, weight: .medium))
              .foregroundStyle(.gray).frame(width: 32, height: 32).background(.gray.opacity(0.14), in: Circle())
          } else {
            RiderBrand(card: card, large: true)
          }
        }
        .frame(width: 98, height: 62).riderTile(Palette.card, 16)
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(
          selected ? Palette.ink : Palette.zooxRule, lineWidth: selected ? 1.6 : 1))
        .overlay(alignment: editable ? .topTrailing : .bottomTrailing) {
          if editable || selected {
            Image(systemName: editable ? "pencil" : "checkmark")
              .font(.system(size: 11, weight: .bold)).foregroundStyle(Palette.onInk)
              .frame(width: editable ? 21 : 26, height: editable ? 21 : 26)
              .background(Palette.ink, in: Circle()).offset(x: 6, y: editable ? -6 : 6)
          }
        }
        Text(label).font(.rider(13, true))
      }
    }
    .disabled(editing && card == nil)
    .accessibilityLabel(editable ? "Manage " + label : label)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }

  @ViewBuilder private func manage(_ card: RiderCard) -> some View {
    Text("Manage card").font(.rider(20, true)).padding(.vertical, 10)
    VStack(spacing: 0) {
      HStack {
        detail("Card number", "•••• •••• •••• " + card.suffix)
        RiderBrand(card: card)
      }.padding(.horizontal, 12)
      Divider()
      HStack(spacing: 0) {
        detail("MM / YY", String(format: "%02d/", card.month) + card.year).padding(.horizontal, 12)
        Divider()
        detail("CVC", "•••").padding(.leading, 12)
        Image(systemName: "creditcard.fill").padding(.trailing, 12)
      }.frame(height: 44)
    }.foregroundStyle(Palette.zooxDim).riderTile(.gray.opacity(0.20), 16)
      .overlay(RoundedRectangle(cornerRadius: 16).stroke(Palette.zooxRule))
    Text("Card details cannot be changed.").font(.rider(12)).foregroundStyle(Palette.zooxDim)
      .padding(.top, 12).padding(.bottom, 37)
    Button {
      if ride.selectedCardID == card.id { ride.selectedCardID = nil }
      ride.cards.removeAll { $0.id == card.id }
      editing = false
      screen = .methods
    } label: {
      Text("Remove").font(.rider(16, true)).foregroundStyle(Color(light: 0xB52C27, dark: 0xFF9088))
        .frame(maxWidth: .infinity, minHeight: 44)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color(light: 0xB52C27, dark: 0xFF9088), lineWidth: 1.5))
    }
  }

  private func detail(_ label: String, _ value: String) -> some View {
    VStack(alignment: .leading, spacing: 1) {
      Text(label).font(.rider(11))
      Text(value).font(.rider(15)).lineLimit(1).minimumScaleFactor(0.7)
    }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
  }
}

struct RiderBrand: View {
  let card: RiderCard?
  var large = false
  var body: some View {
    let brand = card?.brand ?? "Pay"
    Text(brand).font(.system(size: brand == "VISA" ? 16 : 12, weight: .heavy))
      .italic(brand == "VISA").foregroundStyle(card == nil ? .black : Color(hex: 0x163BC7))
      .lineLimit(1).minimumScaleFactor(0.6).padding(2)
      .frame(width: 42, height: 26)
      .background(large && card != nil ? Color.clear : Color.white, in: .rect(cornerRadius: 3))
      .overlay {
        if !large || card == nil {
          RoundedRectangle(cornerRadius: 3).stroke(card == nil ? .black : .gray.opacity(0.3))
        }
      }
      .accessibilityLabel(card?.brand ?? "Apple Pay")
  }
}

private struct NewRiderCard: View {
  let save: (RiderCard) -> Void
  @State private var number = ""
  @State private var expiration = ""
  @State private var security = ""
  @State private var country = "US"
  @State private var postal = ""
  @FocusState private var typing: Bool

  private var card: RiderCard? {
    let digits = number.filter(\.isNumber)
    let date = expiration.filter(\.isNumber)
    guard (13...19).contains(digits.count), date.count == 4,
      let month = Int(date.prefix(2)), (1...12).contains(month),
      (3...4).contains(security.count),
      !postal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
    let brand: String
    switch digits.first {
    case "4": brand = "VISA"
    case "5", "2": brand = "Mastercard"
    case "3": brand = "AMEX"
    case "6": brand = "Discover"
    default: brand = "Card"
    }
    return RiderCard(brand: brand, suffix: String(digits.suffix(4)), month: month, year: String(date.suffix(2)))
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text("Save a new payment method").font(.rider(20, true)).padding(.top, 4)
      HStack {
        Text("Card information").foregroundStyle(Palette.zooxDim)
        Spacer()
        Button {
          typing = false
          number = "4242 4242 4242 4242"
          expiration = "12 / 34"
          security = "123"
          country = "US"
          postal = "94103"
        } label: {
          Label("Scan card", systemImage: "camera.fill")
        }.accessibilityHint("Fills in a sample card for this simulation")
      }.font(.rider(13, true)).frame(minHeight: 44)
      group {
        HStack(spacing: 5) {
          TextField("Card number", text: $number, prompt: Text("Card number").foregroundColor(Palette.zooxDim)).focused($typing).keyboardType(.numberPad)
            .onChange(of: number) {
              let digits = number.filter(\.isNumber).prefix(19)
              number = digits.enumerated().map { i, digit in
                (i > 0 && i % 4 == 0 ? " " : "") + String(digit)
              }.joined()
            }
          HStack(spacing: 4) {
            Text("VISA").italic().foregroundStyle(.blue).background(.white)
            ZStack {
              Circle().fill(.red).offset(x: -3)
              Circle().fill(.orange.opacity(0.9)).offset(x: 3)
            }.frame(width: 12, height: 12).padding(.horizontal, 6).background(.black)
            Text("AMEX").foregroundStyle(.white).background(.blue)
            Text("DISCOVER").font(.system(size: 5, weight: .heavy)).foregroundStyle(.black).background(.white)
          }.font(.system(size: 8, weight: .heavy)).accessibilityHidden(true)
        }.padding(.horizontal, 12).frame(height: 46)
        Divider()
        HStack(spacing: 0) {
          TextField("MM / YY", text: $expiration, prompt: Text("MM / YY").foregroundColor(Palette.zooxDim)).focused($typing).keyboardType(.numberPad)
            .onChange(of: expiration) {
              let digits = expiration.filter(\.isNumber).prefix(4)
              expiration = digits.count > 2 ? String(digits.prefix(2)) + " / " + digits.dropFirst(2) : String(digits)
            }.padding(.horizontal, 12).frame(maxWidth: .infinity)
          Divider()
          HStack {
            SecureField("CVC", text: $security, prompt: Text("CVC").foregroundColor(Palette.zooxDim)).focused($typing).keyboardType(.numberPad)
              .onChange(of: security) { security = String(security.filter(\.isNumber).prefix(4)) }
            Image(systemName: "creditcard.fill").foregroundStyle(Palette.zooxDim)
          }.padding(.horizontal, 12).frame(maxWidth: .infinity)
        }.frame(height: 46)
      }
      Text("Billing address").font(.rider(13, true)).foregroundStyle(Palette.zooxDim)
        .padding(.top, 12).padding(.bottom, 8)
      group {
        Menu {
          Picker("Country or region", selection: $country) {
            ForEach(Locale.Region.isoRegions.map(\.identifier).sorted(), id: \.self) { code in
              Text(Locale.current.localizedString(forRegionCode: code) ?? code).tag(code)
            }
          }
        } label: {
          HStack {
            VStack(alignment: .leading, spacing: 0) {
              Text("Country or region").font(.rider(11)).foregroundStyle(Palette.zooxDim)
              Text(Locale.current.localizedString(forRegionCode: country) ?? country)
            }
            Spacer()
            Image(systemName: "chevron.down")
          }.padding(.horizontal, 12).frame(minHeight: 44).contentShape(.rect)
        }
        Divider()
        let label = country == "US" ? "ZIP" : "Postal code"
        TextField(label, text: $postal, prompt: Text(label).foregroundColor(Palette.zooxDim))
          .focused($typing)
          .keyboardType(country == "US" ? .numberPad : .default)
          .padding(.horizontal, 12).frame(height: 46)
      }
      Text("Simulation only. Use Scan card to fill in sample details. Don’t enter real payment information.")
        .font(.rider(12)).foregroundStyle(Palette.zooxDim).padding(.top, 12).padding(.bottom, 28)
      Button {
        if let card { typing = false; save(card) }
      } label: {
        Text("Save").font(.rider(16, true)).frame(maxWidth: .infinity, minHeight: 44)
          .overlay(alignment: .trailing) { Image(systemName: "lock.fill").padding(.trailing, 14) }
          .foregroundStyle(Palette.onInk.opacity(card == nil ? 0.55 : 1)).riderTile(Palette.ink, 16)
      }.buttonStyle(RiderSaveStyle()).disabled(card == nil)
    }.font(.rider(16)).autocorrectionDisabled()
      .toolbar {
        ToolbarItemGroup(placement: .keyboard) {
          Spacer()
          Button("Done") { typing = false }
        }
      }
  }

  private func group<Content: View>(@ViewBuilder content: () -> Content) -> some View {
    VStack(spacing: 0, content: content).riderTile(Palette.card, 16)
      .overlay(RoundedRectangle(cornerRadius: 16).stroke(Palette.zooxRule))
  }
}


private struct RiderSaveStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.opacity(configuration.isPressed ? 0.75 : 1)
  }
}
