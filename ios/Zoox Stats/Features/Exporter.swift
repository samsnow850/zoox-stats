import SwiftUI

/// Builds export files in the temporary folder.
@MainActor
enum Exporter {
    static func csv(_ rides: [Ride]) throws -> URL {
        var lines = ["Date,Start time,End time,Pickup,Drop-off,Miles,Minutes,Estimated,Fare (USD),Est. price if charged (USD),Vehicle,Plate,Trip ID,Source"]
        for r in Selectors.newestFirst(rides) {
            let miles = Stats.rideMiles(r)
            let minutes = Stats.rideMinutes(r)
            let fare: Int? = r.amountCents ?? (ZooxFare.isFree(r) ? 0 : nil)
            let estimate: Int? = ZooxFare.paidCents(r) == nil ? ZooxFare.estimateCents(r) : nil
            let cols: [String] = [
                Stats.localDay(r).map(Stats.dayKey) ?? "",
                Fmt.time(r.pickupTime ?? r.startTime, in: Stats.rideCalendar(r).timeZone), Fmt.time(r.displayDropoffTime, in: Stats.rideCalendar(r).timeZone),
                r.pickup.name ?? Stats.placeLabel(r.pickup),
                r.dropoff.name ?? Stats.placeLabel(r.dropoff),
                miles.map { Fmt.fixed($0.miles, 2) } ?? "",
                minutes.map { Fmt.fixed($0.minutes, 1) } ?? "",
                (miles?.estimated ?? false) || (minutes?.estimated ?? false) ? "yes" : "no",
                fare.map { Fmt.fixed(Double($0) / 100, 2) } ?? "",
                estimate.map { Fmt.fixed(Double($0) / 100, 2) } ?? "",
                r.vehicleName ?? "", r.plate ?? "", r.id,
                r.isImported ? "Imported receipt" : "Synced",
            ]
            lines.append(cols.map(escape).joined(separator: ","))
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Zoox rides.csv")
        try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        print("[Export] CSV with \(rides.count) rides")
        return url
    }

    private static func escape(_ s: String) -> String {
        s.contains(where: { ",\"\n".contains($0) }) ? "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : s
    }

    static let pageSize = CGSize(width: 612, height: 792)
    static let ridesPerPage = 22

    static func pdf(_ rides: [Ride], title: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Zoox recap.pdf")
        var box = CGRect(origin: .zero, size: pageSize)
        guard let ctx = CGContext(url as CFURL, mediaBox: &box, nil) else { throw CocoaError(.fileWriteUnknown) }
        let stats = Stats.compute(rides, year: nil)
        let sorted = Selectors.newestFirst(rides)
        let days = rides.compactMap(Stats.localDay)
        let chunks = stride(from: 0, to: sorted.count, by: ridesPerPage).map { Array(sorted[$0 ..< min($0 + ridesPerPage, sorted.count)]) }
        var pages: [AnyView] = [AnyView(PDFSummaryPage(stats: stats, title: title, first: days.min(), last: days.max()))]
        for (i, chunk) in chunks.enumerated() {
            pages.append(AnyView(PDFRidesPage(rides: chunk, page: i + 1, pages: chunks.count)))
        }
        for page in pages {
            let renderer = ImageRenderer(content: page.frame(width: pageSize.width, height: pageSize.height))
            renderer.render { _, draw in
                ctx.beginPDFPage(nil)
                draw(ctx)
                ctx.endPDFPage()
            }
        }
        ctx.closePDF()
        print("[Export] PDF with \(pages.count) pages")
        return url
    }
}

private struct PDFSummaryPage: View {
    let stats: WrappedStats
    let title: String
    let first: Date?
    let last: Date?

    var body: some View {
        let impact = Impact.summary(miles: stats.totalMiles, rides: stats.rideCount)
        VStack(alignment: .leading, spacing: 22) {
            Text("ZOOX RIDE RECAP").font(.system(size: 12, weight: .bold)).tracking(2).foregroundStyle(.gray)
            Text(title).font(.system(size: 34, weight: .heavy))
            if let first, let last {
                Text("\(Fmt.dateMedium(first)) to \(Fmt.dateMedium(last))").font(.system(size: 14)).foregroundStyle(.gray)
            }
            Grid(horizontalSpacing: 16, verticalSpacing: 16) {
                GridRow {
                    box("Rides", Fmt.int(stats.rideCount))
                    box("Miles", Fmt.fixed(stats.totalMiles, 1))
                }
                GridRow {
                    box("Time riding", Fmt.duration(stats.totalMinutes))
                    box(stats.paidRides == 0 ? "Would have cost (est.)" : "Spent", (stats.paidRides == 0 ? stats.estimatedValueCents : stats.totalSpendCents).map { Fmt.money($0) } ?? "–")
                }
                GridRow {
                    box("Places", Fmt.int(stats.uniquePlaces))
                    box("CO2 saved (est.)", Impact.kg(impact.co2SavedKg))
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Top places").font(.system(size: 14, weight: .bold))
                ForEach(stats.topDropoffs.prefix(5), id: \.self) { p in
                    HStack { Text(p.label); Spacer(); Text("\(p.count)") }.font(.system(size: 13))
                }
            }
            Spacer()
            Text("Made with Zoox Stats · \(Fmt.dateMedium(Date()))").font(.system(size: 10)).foregroundStyle(.gray)
        }
        .padding(48)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(.black)
        .background(.white)
    }

    private func box(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value).font(.system(size: 26, weight: .heavy))
            Text(label.uppercased()).font(.system(size: 10, weight: .bold)).tracking(1).foregroundStyle(.gray)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color(white: 0.95), in: .rect(cornerRadius: 10))
    }
}

private struct PDFRidesPage: View {
    let rides: [Ride]
    let page: Int
    let pages: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Rides").font(.system(size: 20, weight: .heavy))
                Spacer()
                Text("Page \(page) of \(pages)").font(.system(size: 10)).foregroundStyle(.gray)
            }
            .padding(.bottom, 12)
            ForEach(rides) { r in
                HStack(alignment: .top, spacing: 10) {
                    Text(Fmt.dateMedium(Stats.localDay(r))).frame(width: 82, alignment: .leading)
                    Text(Selectors.rideTitle(r)).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                    Text(Stats.rideMiles(r).map { Fmt.miles($0.miles) } ?? "").frame(width: 56, alignment: .trailing)
                    Text(Stats.rideMinutes(r).map { Fmt.duration($0.minutes) } ?? "").frame(width: 64, alignment: .trailing)
                }
                .font(.system(size: 10))
                .padding(.vertical, 7)
                Divider()
            }
            Spacer()
        }
        .padding(48)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(.black)
        .background(.white)
    }
}

/// Export screen: CSV for spreadsheets, PDF recap to send.
struct ExportView: View {
    @Environment(RideStore.self) private var store
    @State private var csvURL: URL?
    @State private var pdfURL: URL?
    @State private var failed: String?

    var body: some View {
        ScreenScroll {
            VStack(alignment: .leading, spacing: 6) {
                Text(Fmt.rides(store.rides.count)).font(AppFont.display(56))
                Text("ready to export from \(store.selectedAccount?.name ?? (store.accounts.count > 1 ? "all accounts" : "your account"))")
                    .font(AppFont.zoox(15, relativeTo: .subheadline)).foregroundStyle(Palette.zooxDim)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            exportCard(
                symbol: "tablecells.fill", tint: Palette.distance, title: "Spreadsheet (CSV)",
                detail: "Every ride with date, pickup, drop-off, miles, time and fare. Opens in Numbers, Excel or Google Sheets.",
                url: csvURL, label: "Share CSV", id: "export-csv"
            )
            exportCard(
                symbol: "doc.richtext.fill", tint: Palette.place, title: "PDF recap",
                detail: "A summary page with your totals and top places, followed by your full ride list.",
                url: pdfURL, label: "Share PDF", id: "export-pdf"
            )
            if let failed { Notice(tone: .error, text: failed) }
        }
        .zooxPage("Export")
        .task(id: store.version) { build() }
    }

    private func build() {
        do {
            csvURL = try Exporter.csv(store.rides)
            pdfURL = try Exporter.pdf(store.rides, title: store.selectedAccount?.name ?? "My Zoox rides")
        } catch {
            print("[Export] failed: \(error)")
            failed = "Couldn't create the files: \(error.localizedDescription)"
        }
    }

    private func exportCard(symbol: String, tint: Color, title: String, detail: String, url: URL?, label: String, id: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                IconChip(symbol: symbol, tint: tint, size: 44)
                Text(title).font(AppFont.zoox(17, strong: true, relativeTo: .headline))
            }
            Text(detail).font(AppFont.zoox(15, relativeTo: .subheadline)).foregroundStyle(Palette.zooxDim)
            if let url {
                ShareLink(item: url) { Label(label, systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }
                    .buttonStyle(.pill)
                    .accessibilityIdentifier(id)
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 50)
            }
        }
        .padding(18)
        .cardSurface()
    }
}
