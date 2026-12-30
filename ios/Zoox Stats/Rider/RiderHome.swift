import SwiftUI

struct RiderHome: View {
  @Environment(RiderSession.self) private var ride
  @Environment(LiveRide.self) private var live
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let insets: EdgeInsets
  @Binding var expanded: Bool
  @State private var fieldTop: CGFloat = 165
  @State private var cardTop: CGFloat = 315
  @Namespace private var viewport
  private let cardHeight: CGFloat = 380

  var body: some View {
    GeometryReader { geo in
      let searchY = expanded ? 16 : max(16, fieldTop)
      let progress = min(1, max(0, (110 - searchY) / 94))
      let width = geo.size.width
      let fullHeight = geo.size.height + insets.top + insets.bottom
      ZStack(alignment: .top) {
        ScrollView {
          VStack(spacing: 0) {
            Color.clear.frame(height: 64)
            let hour = Calendar.current.component(.hour, from: .now)
            Text("Good \(hour < 12 ? "morning" : hour < 17 ? "afternoon" : "evening"), \(ride.firstName)!")
              .font(.rider(20)).foregroundStyle(Palette.zooxDim).padding(.top, 12)
            Text("Let's find you a ride").font(.rider(28)).padding(.top, 10)
            // Reserve the field's resting height. The one visible field stays above the feed.
            Color.clear.frame(height: 60)
              .onGeometryChange(for: CGFloat.self) {
                $0.frame(in: .named(viewport)).minY
              } action: {
                fieldTop = $0
              }
              .padding(.top, 16)
            HStack(spacing: 12) {
              RiderShortcut(page: .homeShortcut)
              RiderShortcut(page: .workShortcut)
            }.padding(.top, 12).opacity(ride.drawer ? 0 : 1)
            if ride.hasLiveTrip && ride.detachedFromLive {
              Button {
                ride.rejoinLiveTrip(live: live)
              } label: {
                HStack(spacing: 10) {
                  Circle().fill(Palette.accent).frame(width: 8, height: 8)
                  Text(live.trip?.title ?? "Active Zoox ride").font(.rider(16, true))
                  Spacer()
                  Text("View").font(.rider(14, true)).foregroundStyle(Palette.accent)
                  Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Palette.zooxDim)
                }
                .padding(.horizontal, 16).frame(minHeight: 50)
                .riderTile(Palette.card, 16)
              }.padding(.top, 12)
            }
            Button {
              setExpanded(true)
            } label: {
              Color.clear.frame(height: cardHeight).contentShape(Rectangle())
                .onGeometryChange(for: CGFloat.self) {
                  $0.frame(in: .named(viewport)).minY
                } action: {
                  cardTop = $0
                }
            }.accessibilityLabel("Expand map").padding(.top, 18)
            RiderFeed().padding(.top, 16)
          }.padding(.horizontal, 20)
        }.scrollDisabled(expanded).accessibilityHidden(expanded)
          .coordinateSpace(name: viewport)

        // Keep the Mapbox map mounted as the card grows and preserve the feed's scroll position.
        RiderZone(
          city: ride.activeCity,
          home: true,
          expanded: expanded,
          bottomMargin: expanded ? max(34, insets.bottom + 10) : 12,
          userPoint: ride.userLocation
        )
        .frame(width: expanded ? width : max(0, width - 40), height: expanded ? fullHeight : cardHeight)
        .overlay(alignment: .topTrailing) {
          RiderGlyph(kind: .expand).frame(width: 20, height: 20).riderSquare().padding(12)
            .opacity(expanded ? 0 : min(1, max(0, (cardTop - 54) / 24))).allowsHitTesting(false)
        }
        .offset(y: expanded ? -insets.top : cardTop)

        RiderBar(collapse: expanded ? { setExpanded(false) } : nil).padding(.horizontal, 20)
          .padding(.top, 16)
        Button {
          ride.pickingOrigin = false
          ride.pages.append(.search)
        } label: {
          HStack(spacing: 10) {
            RiderGlyph(kind: .search).frame(width: 20, height: 20)
            Text("Where to?").font(.rider(18)).lineLimit(1).minimumScaleFactor(0.7)
              .foregroundStyle(Color(light: 0x606361, dark: 0xACA9A4))
            Spacer(minLength: 0)
          }.padding(.horizontal, 15).frame(height: 60 - 12 * progress)
            .riderTile(Color(light: 0xFFFEFC, dark: 0x1D1D1D), 18)
            .shadow(color: .black.opacity(0.16 * progress), radius: 8, y: 2)
        }.padding(.horizontal, 20 + 68 * progress).offset(y: searchY).opacity(ride.drawer ? 0 : 1)
      }
      .frame(width: width, height: geo.size.height, alignment: .top)
    }
  }
  private func setExpanded(_ value: Bool) {
    withAnimation(reduceMotion ? nil : .spring(duration: 0.48, bounce: 0.08)) { expanded = value }
  }
}

struct RiderBar: View {
  @Environment(RiderSession.self) var ride
  var collapse: (() -> Void)? = nil
  var body: some View {
    HStack {
      if let collapse {
        Button(action: collapse) {
          RiderGlyph(kind: .back).frame(width: 18, height: 18).riderSquare()
        }.accessibilityLabel("Back")
      } else {
        Button {
          ride.drawer = true
        } label: {
          Text(ride.initials).font(.rider(18, true)).foregroundStyle(Color(light: 0x1D1D1D, dark: 0x8BDBC3))
            .riderSquare()
        }.accessibilityLabel(ride.initials).opacity(ride.drawer ? 0 : 1).transaction { $0.animation = nil }
      }
      Spacer()
      help
    }
  }

  private var help: some View {
    Button {
      ride.pages.append(.help)
    } label: {
      VStack(spacing: 0) {
        Text("?").font(.rider(18, true))
        Text("Help").font(.rider(14))
      }.riderSquare()
    }
  }
}

struct RiderGlyph: View {
  enum Kind { case search, expand, back, info, externalLink, close, card, map, help, history, settings }
  let kind: Kind
  var body: some View {
    Canvas { context, size in
      context.scaleBy(x: size.width / 20, y: size.height / 20)
      var path = Path()
      switch kind {
      case .card:
        path.addRoundedRect(
          in: CGRect(x: 0, y: 2, width: 20, height: 16), cornerSize: CGSize(width: 4, height: 4))
        path.addRect(CGRect(x: 0, y: 7, width: 20, height: 2))
        context.fill(path, with: .foreground, style: FillStyle(eoFill: true))
        return
      case .map:
        for i in 0...2 {
          let x = CGFloat(i) * 7
          let y: CGFloat = i == 1 ? 2 : 4
          path.addLines([
            CGPoint(x: x, y: y), CGPoint(x: x + 5.5, y: 6 - y), CGPoint(x: x + 5.5, y: 20 - y),
            CGPoint(x: x, y: y + 14),
          ])
          path.closeSubpath()
        }
        context.fill(path, with: .foreground)
        return
      case .help:
        path.addRoundedRect(
          in: CGRect(x: 0, y: 0, width: 20, height: 20), cornerSize: CGSize(width: 7, height: 7))
        context.fill(path, with: .foreground)
        path = Path()
        path.move(to: CGPoint(x: 7, y: 7))
        path.addCurve(
          to: CGPoint(x: 10, y: 12), control1: CGPoint(x: 7, y: 1), control2: CGPoint(x: 19, y: 6))
        var mark = path.strokedPath(.init(lineWidth: 2, lineCap: .round))
        mark.addEllipse(in: CGRect(x: 8.8, y: 14, width: 2.4, height: 2.4))
        context.blendMode = .destinationOut
        context.fill(mark, with: .foreground)
        return
      case .history:
        path.move(to: CGPoint(x: 5, y: 3))
        path.addLine(to: CGPoint(x: 14.5, y: 3))
        path.addCurve(to: CGPoint(x: 14.5, y: 10), control1: CGPoint(x: 19.2, y: 3), control2: CGPoint(x: 19.2, y: 10))
        path.addLine(to: CGPoint(x: 5.5, y: 10))
        path.addCurve(to: CGPoint(x: 5.5, y: 17), control1: CGPoint(x: 0.8, y: 10), control2: CGPoint(x: 0.8, y: 17))
        path.addLine(to: CGPoint(x: 16, y: 17))
        path.addEllipse(in: CGRect(x: 1.5, y: 1.25, width: 3.5, height: 3.5))
        context.fill(Path(ellipseIn: CGRect(x: 14, y: 14.5, width: 5, height: 5)), with: .foreground)
      case .settings:
        context.fill(Path(ellipseIn: CGRect(x: 0, y: 0, width: 20, height: 20)), with: .foreground)
        context.blendMode = .destinationOut
        path.addEllipse(in: CGRect(x: 6.4, y: 6.4, width: 7.2, height: 7.2))
        for i in 0..<6 {
          let angle = (CGFloat(i) + 0.5) * .pi / 3
          path.addEllipse(in: CGRect(x: 7 + 11.5 * cos(angle), y: 7 + 11.5 * sin(angle), width: 6, height: 6))
        }
        context.fill(path, with: .foreground)
        return
      case .search:
        path.addEllipse(in: CGRect(x: 2, y: 2, width: 14, height: 14))
        path.move(to: CGPoint(x: 14, y: 14))
        path.addLine(to: CGPoint(x: 19, y: 19))
      case .expand:
        path.move(to: CGPoint(x: 10, y: 2))
        path.addLine(to: CGPoint(x: 16, y: 2))
        path.addQuadCurve(to: CGPoint(x: 18, y: 4), control: CGPoint(x: 18, y: 2))
        path.addLine(to: CGPoint(x: 18, y: 10))
        path.move(to: CGPoint(x: 2, y: 10))
        path.addLine(to: CGPoint(x: 2, y: 16))
        path.addQuadCurve(to: CGPoint(x: 4, y: 18), control: CGPoint(x: 2, y: 18))
        path.addLine(to: CGPoint(x: 10, y: 18))
      case .back:
        path.addLines([CGPoint(x: 14, y: 2), CGPoint(x: 6, y: 10), CGPoint(x: 14, y: 18)])
      case .info:
        path.addRoundedRect(
          in: CGRect(x: 1, y: 1, width: 18, height: 18), cornerSize: CGSize(width: 7, height: 7))
        let corner = CGSize(width: 0.7, height: 0.7)
        var mark = Path()
        mark.addRoundedRect(in: CGRect(x: 8.9, y: 4.7, width: 2.2, height: 2.3), cornerSize: corner)
        mark.addRoundedRect(in: CGRect(x: 9, y: 9, width: 2, height: 6), cornerSize: corner)
        context.fill(mark, with: .foreground)
      case .externalLink:
        path.move(to: CGPoint(x: 7, y: 4))
        path.addLine(to: CGPoint(x: 6, y: 4))
        path.addQuadCurve(to: CGPoint(x: 2, y: 8), control: CGPoint(x: 2, y: 4))
        path.addLine(to: CGPoint(x: 2, y: 14))
        path.addQuadCurve(to: CGPoint(x: 6, y: 18), control: CGPoint(x: 2, y: 18))
        path.addLine(to: CGPoint(x: 12, y: 18))
        path.addQuadCurve(to: CGPoint(x: 16, y: 14), control: CGPoint(x: 16, y: 18))
        path.addLine(to: CGPoint(x: 16, y: 13))
        path.move(to: CGPoint(x: 11, y: 2))
        path.addLine(to: CGPoint(x: 16, y: 2))
        path.addQuadCurve(to: CGPoint(x: 18, y: 4), control: CGPoint(x: 18, y: 2))
        path.addLine(to: CGPoint(x: 18, y: 9))
        path.move(to: CGPoint(x: 17, y: 3))
        path.addLine(to: CGPoint(x: 9, y: 11))
      case .close:
        path.addLines([CGPoint(x: 2, y: 2), CGPoint(x: 18, y: 18)])
        path.addLines([CGPoint(x: 18, y: 2), CGPoint(x: 2, y: 18)])
      }
      context.stroke(
        path, with: .foreground,
        style: StrokeStyle(
          lineWidth: 2, lineCap: kind == .expand || kind == .externalLink ? .square : .round, lineJoin: .round))
    }.accessibilityHidden(true)
  }
}

private struct RiderShortcut: View {
  @Environment(RiderSession.self) private var ride
  @State private var showingOptions = false
  @State private var pendingAction: ShortcutPanel.Action?
  let page: RiderSession.Page
  private var title: String { page.rawValue }
  var body: some View {
    let stop = ride.shortcuts[title]
    HStack(spacing: 0) {
      Button {
        ride.pickingOrigin = false
        if let stop { ride.choose(stop) } else { ride.pages.append(page) }
      } label: {
        HStack(spacing: 9) {
          Image(systemName: page == .homeShortcut ? "house.fill" : "briefcase.fill")
            .font(.system(size: 16)).foregroundStyle(Palette.zooxDim)
          VStack(alignment: .leading, spacing: 1) {
            Text(stop == nil ? "Add " + title : title).font(.rider(16, true)).lineLimit(1)
              .minimumScaleFactor(0.8)
            if let stop {
              Text(stop.name).font(.rider(12)).foregroundStyle(Palette.zooxDim).lineLimit(1)
            }
          }
        }.padding(.leading, 14).padding(.trailing, stop == nil ? 14 : 0).frame(
          maxWidth: .infinity, minHeight: 52, alignment: stop == nil ? .center : .leading
        ).contentShape(Rectangle())
      }.accessibilityHint(stop == nil ? "Choose a place" : "Preview trip")
      if let stop {
        Button {
          showingOptions = true
        } label: {
          Image(systemName: "ellipsis").font(.system(size: 16, weight: .semibold)).frame(
            width: 44, height: 52
          ).contentShape(Rectangle())
        }
        .accessibilityLabel(title + " options").accessibilityValue(stop.name)
        .bottomPanel(isPresented: $showingOptions, style: .compact) {
          ShortcutPanel(title: title, address: stop.name, action: $pendingAction)
        }
      }
    }.frame(maxWidth: .infinity).riderTile(Palette.card, 16)
    .onChange(of: showingOptions) {
      // Let the panel finish closing before navigating or removing its presenting button.
      guard !showingOptions, let action = pendingAction else { return }
      pendingAction = nil
      switch action {
      case .edit: ride.pages.append(page)
      case .remove: ride.updateShortcut(page, stop: nil)
      }
    }
  }
}

private struct ShortcutPanel: View {
  enum Action { case edit, remove }
  @Environment(\.closePanel) private var close
  let title: String
  let address: String
  @Binding var action: Action?

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack {
        Text(title).font(.rider(22, true)).accessibilityAddTraits(.isHeader)
        Spacer()
        Button { close() } label: {
          Image(systemName: "xmark").font(.system(size: 16, weight: .semibold))
            .frame(width: 44, height: 44)
        }.accessibilityLabel("Close").padding(.trailing, -12)
      }
      Text(address).font(.rider(15)).foregroundStyle(Palette.zooxDim).padding(.bottom, 20)
      VStack(spacing: 0) {
        Button {
          action = .edit
          close()
        } label: {
          row("Edit " + title, icon: "pencil")
        }
        Divider()
        Button(role: .destructive) {
          action = .remove
          close()
        } label: {
          row("Remove " + title, icon: "trash").foregroundStyle(Palette.danger)
        }
      }.riderTile()
    }
    .buttonStyle(.plain).foregroundStyle(Palette.ink)
    .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 16)
    .background {
      GeometryReader { geo in
        Color.clear.preference(key: PanelSummaryHeight.self, value: geo.size.height)
      }
    }
  }

  private func row(_ label: String, icon: String) -> some View {
    HStack(spacing: 14) {
      Image(systemName: icon).frame(width: 22)
      Text(label).font(.rider(17))
    }
    .padding(.horizontal, 16).frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
    .contentShape(.rect)
  }
}
