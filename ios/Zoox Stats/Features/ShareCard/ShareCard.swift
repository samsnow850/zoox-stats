import SwiftUI

/// The shareable ride card, laid out separately for each format so nothing overflows.
/// Drawn at 1x points and rendered at 3x for Photos.
struct ShareCard: View {
    let data: ShareCardData
    let options: ShareCardOptions

    private var theme: ShareTheme { options.theme }

    var body: some View {
        let size = options.format.size
        ZStack(alignment: .topLeading) {
            theme.background(size: size)
            Group {
                switch options.format {
                case .story: story
                case .square: square
                case .wide: wide
                }
            }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .foregroundStyle(theme.foreground)
        .environment(\.colorScheme, theme == .midnight ? .dark : .light)
    }

    // MARK: Layouts

    private var story: some View {
        VStack(alignment: .leading, spacing: 0) {
            header(titleSize: 0)
            Text(data.title.uppercased())
                .font(AppFont.display(38)).lineLimit(1).minimumScaleFactor(0.5)
                .padding(.top, 18)
            Spacer(minLength: 4)
            CardVehicle(width: 300, theme: theme).frame(maxWidth: .infinity)
            Spacer(minLength: 4)
            bigNumber(size: 96)
            if let line = cityLine { Text(line).font(.system(size: 13, weight: .semibold)).foregroundStyle(theme.muted).padding(.top, 2) }
            tiles(columns: 2, valueSize: 26).padding(.top, 14)
            if options.showChart {
                CardBars(values: data.buckets, labels: data.bucketLabels, theme: theme, height: 46).chartColumns(data.points).padding(.top, 14)
            }
            footer.padding(.top, 14)
        }
        .padding(26)
    }

    private var square: some View {
        VStack(alignment: .leading, spacing: 0) {
            header(titleSize: 24)
            HStack(alignment: .center, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    bigNumber(size: 80)
                    if let line = cityLine { Text(line).font(.system(size: 11, weight: .semibold)).foregroundStyle(theme.muted) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                CardVehicle(width: 196, theme: theme)
            }
            .frame(height: 124)
            .padding(.top, 6)
            tiles(columns: 4, valueSize: 19).padding(.top, 8)
            Spacer(minLength: 6)
            if options.showChart {
                CardBars(values: data.buckets, labels: data.bucketLabels, theme: theme, height: 30).chartColumns(data.points)
            }
            footer.padding(.top, 10)
        }
        .padding(22)
    }

    private var wide: some View {
        HStack(alignment: .top, spacing: 20) {
            VStack(alignment: .leading, spacing: 0) {
                wordmark
                Text(data.title.uppercased())
                    .font(AppFont.display(28)).lineLimit(1).minimumScaleFactor(0.5)
                    .padding(.top, 8)
                Spacer(minLength: 2)
                bigNumber(size: 78)
                if let line = cityLine { Text(line).font(.system(size: 11, weight: .semibold)).foregroundStyle(theme.muted) }
                tiles(columns: 2, valueSize: 20).padding(.top, 10)
            }
            .frame(width: 262)
            VStack(alignment: .trailing, spacing: 0) {
                datePill
                Spacer(minLength: 0)
                CardVehicle(width: 290, theme: theme)
                Spacer(minLength: 0)
                if options.showChart {
                    CardBars(values: data.buckets, labels: data.bucketLabels, theme: theme, height: 34).chartColumns(data.points)
                }
                footer.padding(.top, 10)
            }
            .frame(maxWidth: .infinity)
        }
        .padding(24)
    }

    // MARK: Pieces

    private var wordmark: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Circle().fill(theme.accent).frame(width: 7, height: 7)
                Text("ZOOX STATS").font(AppFont.title(10)).tracking(2).foregroundStyle(theme.accent)
            }
            if let name = options.name?.trimmingCharacters(in: .whitespaces), !name.isEmpty {
                Text("\(name.uppercased())'S RECAP").font(AppFont.title(10)).tracking(1.2).foregroundStyle(theme.muted)
                    .lineLimit(1)
            }
        }
    }

    private var datePill: some View {
        Text(data.rangeLabel.uppercased())
            .font(AppFont.title(9.5)).tracking(0.6)
            .multilineTextAlignment(.trailing)
            .lineLimit(2).minimumScaleFactor(0.7)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(theme.tile, in: .capsule)
            .frame(maxWidth: 170, alignment: .trailing)
    }

    /// Wordmark and name on the left, the dates on the right; the square card also puts its title here.
    private func header(titleSize: CGFloat) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                wordmark
                if titleSize > 0 {
                    Text(data.title.uppercased()).font(AppFont.display(titleSize)).lineLimit(1).minimumScaleFactor(0.5)
                }
            }
            Spacer(minLength: 0)
            datePill
        }
    }

    private func bigNumber(size: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(Fmt.int(data.rides)).font(AppFont.display(size)).lineLimit(1).minimumScaleFactor(0.5)
            Text(data.rides == 1 ? "RIDE" : "RIDES").font(AppFont.title(size * 0.17)).foregroundStyle(theme.accent)
        }
        .padding(.vertical, -size * 0.1)
    }

    private var cityLine: String? {
        guard options.showCity, let city = data.city else { return nil }
        return "Mostly around \(city)"
    }

    private struct Stat: Identifiable {
        var value: String
        var label: String
        var id: String { label }
    }

    private var stats: [Stat] {
        var out = [
            Stat(value: Fmt.miles(data.miles), label: "DISTANCE"),
            Stat(value: data.minutes > 0 ? Fmt.duration(data.minutes) : "–", label: "ON BOARD"),
            Stat(value: Fmt.int(data.vehicles), label: data.vehicles == 1 ? "ZOOX" : "ZOOXES"),
        ]
        if options.showSpent, let cents = data.spentCents {
            out.append(Stat(value: (data.spentEstimated ? "≈" : "") + Fmt.money(cents), label: data.spentEstimated ? "WOULD COST" : "SPENT"))
        } else {
            out.append(Stat(value: Fmt.int(data.places), label: "PLACES"))
        }
        return out
    }

    private func tiles(columns: Int, valueSize: CGFloat) -> some View {
        let grid = Array(repeating: GridItem(.flexible(), spacing: 8), count: columns)
        return LazyVGrid(columns: grid, alignment: .leading, spacing: 8) {
            ForEach(stats) { s in
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.value).font(AppFont.display(valueSize)).lineLimit(1).minimumScaleFactor(0.45)
                    Text(s.label).font(.system(size: 8, weight: .heavy))
                        .tracking(columns == 4 ? 0.45 : 1).foregroundStyle(theme.muted)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
                .padding(.horizontal, 10).padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(theme.tile, in: .rect(cornerRadius: 12, style: .continuous))
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 6) {
            if let b = data.busiestDay {
                Image(systemName: "flame.fill").font(.system(size: 9, weight: .bold)).foregroundStyle(theme.accent)
                Text("BUSIEST DAY \(b.label.uppercased()) · \(b.count) RIDES").font(.system(size: 8.5, weight: .heavy)).tracking(1)
                    .foregroundStyle(theme.muted).lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
            Text("Zoox Stats").font(.system(size: 9, weight: .heavy, design: .rounded)).foregroundStyle(theme.muted)
        }
    }
}

/// The Zoox with a soft floor shadow.
struct CardVehicle: View {
    let width: CGFloat
    let theme: ShareTheme

    var body: some View {
        ZStack {
            Ellipse()
                .fill(Color.black.opacity(theme == .midnight ? 0.55 : 0.22))
                .frame(width: width * 0.78, height: width * 0.06)
                .blur(radius: width * 0.025)
                .offset(y: width * 0.25)
            ZooxVehicleImage()
                .frame(width: width)
        }
        .frame(width: width, height: width * 0.58)
    }
}

/// Small bar chart for the card: one bar per day, week or month.
struct CardBars: View {
    let values: [Int]
    let labels: [String]
    let theme: ShareTheme
    var height: CGFloat = 40

    var body: some View {
        let top = max(1, values.max() ?? 1)
        let gap: CGFloat = values.count > 20 ? 2 : 4
        VStack(spacing: 4) {
            HStack(alignment: .bottom, spacing: gap) {
                ForEach(Array(values.enumerated()), id: \.offset) { _, v in
                    RoundedRectangle(cornerRadius: values.count > 20 ? 1.5 : 3, style: .continuous)
                        .fill(v == 0 ? theme.barOff : theme.accent)
                        .frame(maxWidth: .infinity)
                        .frame(height: v == 0 ? 3 : max(4, height * CGFloat(v) / CGFloat(top)))
                }
            }
            .frame(height: height, alignment: .bottom)
            HStack(spacing: gap) {
                ForEach(Array(values.indices), id: \.self) { i in
                    Text(labels.indices.contains(i) ? labels[i] : "")
                        .font(.system(size: 7.5, weight: .bold)).foregroundStyle(theme.muted)
                        .lineLimit(1).fixedSize()
                        .frame(width: 0)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }
}
