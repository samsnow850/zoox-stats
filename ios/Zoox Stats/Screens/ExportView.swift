import SwiftUI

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
        csvURL = nil
        pdfURL = nil
        failed = nil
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
