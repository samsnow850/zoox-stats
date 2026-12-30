import SwiftUI
import UIKit

/// Build a ride card: pick the dates, size, colors and what to show, then save or share it.
struct WeekShareView: View {
    @Environment(RideStore.self) private var store
    /// What the rider typed over their Zoox name. Empty means "use the name from Zoox".
    @AppStorage("zoox.share.nameOverride") private var nameOverride = ""
    @AppStorage("zoox.share.showName2") private var showName = true
    @AppStorage("zoox.share.showSpent") private var showSpent = true
    @AppStorage("zoox.share.showCity") private var showCity = true
    @AppStorage("zoox.share.showChart") private var showChart = true
    @AppStorage("zoox.share.theme") private var theme: ShareTheme = .midnight
    @AppStorage("zoox.share.period") private var savedPeriod: SharePeriod = .thisWeek
    // A month opened from Trip history shouldn't replace the usual sharing preference.
    var month: Date? = nil
    @State private var historyPeriod: SharePeriod = .selectedMonth
    private var period: SharePeriod { month == nil ? savedPeriod : historyPeriod }
    @State private var format: CardFormat = .story
    @State private var customStart = Calendar.current.date(byAdding: .day, value: -6, to: Date()) ?? Date()
    @State private var customEnd = Date()
    @State private var image: UIImage?
    @State private var sharing = false
    @State private var outcome: PhotoSaver.Outcome?

    private var zooxName: String? { store.riderName }
    private var cardName: String? {
        guard showName else { return nil }
        let typed = nameOverride.trimmingCharacters(in: .whitespaces)
        return typed.isEmpty ? zooxName : typed
    }

    private var options: ShareCardOptions {
        ShareCardOptions(format: format, theme: theme, name: cardName, showSpent: showSpent, showCity: showCity, showChart: showChart)
    }

    private var customRange: ClosedRange<Date> {
        if period == .selectedMonth, let month, let interval = Stats.calendar.dateInterval(of: .month, for: month) {
            return interval.start ... Date(timeIntervalSinceReferenceDate: interval.end.timeIntervalSinceReferenceDate.nextDown)
        }
        return min(customStart, customEnd) ... max(customStart, customEnd)
    }

    private func periodTitle(_ value: SharePeriod) -> String {
        if value == .selectedMonth, let month { return month.formatted(.dateTime.month(.wide).year()) }
        return value.rawValue
    }

    var body: some View {
        let data = ShareCardData.make(store.rides, period: period, custom: customRange, now: Date())
        ScreenScroll {
            preview(data)
            PillSegments(selection: $format.animation(.spring(duration: 0.4)), options: CardFormat.allCases.map { .init(value: $0, title: $0.rawValue, symbol: $0.symbol) })
            datesPanel
            themePicker
            namePanel
            Panel(title: "Show on card") {
                Toggle(isOn: $showSpent) { InfoRow(symbol: "creditcard.fill", tint: Palette.money, title: "Amount spent", subtitle: "Shows places visited when off") }
                Toggle(isOn: $showCity) { InfoRow(symbol: "building.2.fill", tint: Palette.place, title: "City", subtitle: data.city) }
                Toggle(isOn: $showChart) { InfoRow(symbol: "chart.bar.fill", tint: Palette.accent, title: "Ride chart") }
            }
            .tint(Palette.accent)
            actions
        }
        .chartInspector()
        .zooxPage("Share your rides")
        .task(id: RenderKey(options: options, period: period, start: customRange.lowerBound, end: customRange.upperBound, version: store.version)) {
            render(data)
        }
        .sensoryFeedback(.success, trigger: outcome) { _, new in new == .saved }
        .sheet(isPresented: $sharing) {
            if let image {
                ActivitySheet(items: [PhotoSaver.jpegFile(image, name: "My Zoox rides").map { $0 as Any } ?? image])
                    .presentationDetents([.medium, .large])
                    .ignoresSafeArea()
            }
        }
    }

    private struct RenderKey: Equatable {
        var options: ShareCardOptions
        var period: SharePeriod
        var start: Date
        var end: Date
        var version: Int
    }

    // MARK: Sections

    private func preview(_ data: ShareCardData) -> some View {
        let size = format.size
        let maxW: CGFloat = 340, maxH: CGFloat = 460
        let scale = min(maxW / size.width, maxH / size.height)
        return ShareCard(data: data, options: options)
            .scaleEffect(scale)
            .frame(width: size.width * scale, height: size.height * scale)
            .clipShape(.rect(cornerRadius: 22, style: .continuous))
            .shadow(color: .black.opacity(0.3), radius: 20, y: 12)
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier("share-card-preview")
    }

    private var datesPanel: some View {
        Panel(title: "Dates") {
            Menu {
                Picker("Dates", selection: month == nil ? $savedPeriod : $historyPeriod) {
                    ForEach(SharePeriod.allCases.filter { $0 != .selectedMonth || month != nil }) { p in
                        Label(periodTitle(p), systemImage: p.symbol).tag(p)
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    InfoRow(symbol: period.symbol, tint: Palette.accent, title: periodTitle(period), subtitle: rangeSubtitle)
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(.tertiary)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("share-period")
            if period == .custom {
                DatePicker("From", selection: $customStart, in: ...Date(), displayedComponents: .date)
                    .accessibilityIdentifier("share-from")
                DatePicker("To", selection: $customEnd, in: customStart ... Date(), displayedComponents: .date)
                    .accessibilityIdentifier("share-to")
            }
        }
        .tint(Palette.accent)
    }

    private var rangeSubtitle: String {
        ShareCardData.make([], period: period, custom: customRange, now: Date()).rangeLabel
    }

    private var themePicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(title: "Style")
            HStack(spacing: 10) {
                ForEach(ShareTheme.allCases) { t in
                    Button {
                        Haptic.tick()
                        withAnimation(.snappy) { theme = t }
                    } label: {
                        VStack(spacing: 6) {
                            LinearGradient(colors: t.swatch, startPoint: .topLeading, endPoint: .bottomTrailing)
                                .frame(height: 44)
                                .clipShape(.rect(cornerRadius: 12, style: .continuous))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(theme == t ? Palette.accent : Palette.hairline, lineWidth: theme == t ? 2.5 : 1)
                                }
                            Text(t.rawValue).font(.caption.weight(theme == t ? .semibold : .regular))
                                .foregroundStyle(theme == t ? .primary : .secondary)
                        }
                    }
                    .buttonStyle(PressScaleStyle())
                    .accessibilityIdentifier("share-theme-\(t.rawValue.lowercased())")
                }
            }
        }
    }

    private var namePanel: some View {
        Panel(title: "Your name", footer: nameFooter) {
            Toggle(isOn: $showName.animation()) { InfoRow(symbol: "person.fill", tint: Palette.money, title: "Show my name") }
                .tint(Palette.accent)
            if showName {
                HStack {
                    TextField(zooxName ?? "Your first name", text: $nameOverride)
                        .font(.body.weight(.medium))
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("share-name")
                    if !nameOverride.isEmpty, zooxName != nil {
                        Button("Use Zoox name") { nameOverride = "" }
                            .font(.footnote.weight(.semibold)).foregroundStyle(Palette.accent)
                    }
                }
            }
        }
    }

    private var nameFooter: String {
        if let zooxName {
            return nameOverride.isEmpty ? "\"\(zooxName)\" comes from your Zoox account. Type to change it." : "Using your own spelling instead of \"\(zooxName)\" from Zoox."
        }
        return "Zoox didn't share your name, so type it here. It's only used on the card."
    }

    private var actions: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button(action: save) {
                    Label(outcome == .saved ? "Saved" : "Save to Photos", systemImage: outcome == .saved ? "checkmark" : "square.and.arrow.down").frame(maxWidth: .infinity)
                }
                .buttonStyle(.pill)
                .accessibilityIdentifier("save-week-card")
                Button { sharing = true } label: { Label("Share", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }
                    .buttonStyle(.pillQuiet)
                    .accessibilityIdentifier("share-week-card")
            }
            .disabled(image == nil)
            if outcome == .denied {
                Notice(tone: .warn, text: "Photos access is off. Turn on \"Add Photos Only\" for this app in Settings to save cards.")
            } else if case let .failed(message) = outcome {
                Notice(tone: .error, text: "Couldn't save: \(message)")
            }
        }
    }

    // MARK: Output

    private func render(_ data: ShareCardData) {
        let renderer = ImageRenderer(content: ShareCard(data: data, options: options))
        renderer.scale = 3
        image = renderer.uiImage
        outcome = nil
        if let image { print("[Share] rendered \(format.rawValue) card \(Int(image.size.width * image.scale))x\(Int(image.size.height * image.scale)), \(data.rides) rides") }
    }

    private func save() {
        guard let image else { return }
        Task { outcome = await PhotoSaver.save(image) }
    }
}
