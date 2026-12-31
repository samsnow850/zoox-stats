import Observation
import SwiftUI
import WidgetKit

/// The rider's widget designs, and the numbers their previews show.
@MainActor
@Observable
final class WidgetStudio {
    private(set) var designs = WidgetDesigns.load()
    private(set) var data = WidgetData.sample
    private(set) var isSample = true

    func refresh(rides: [Ride], goal: Int) async {
        guard !rides.isEmpty else {
            data = .sample
            isSample = true
            return
        }
        data = await Self.build(rides, goal: goal)
        isSample = false
    }

    @concurrent
    private static func build(_ rides: [Ride], goal: Int) async -> WidgetData { WidgetBridge.data(rides, goal: goal) }

    func save(_ design: WidgetDesign) {
        if let i = designs.firstIndex(where: { $0.id == design.id }) { designs[i] = design } else { designs.insert(design, at: 0) }
        commit()
    }

    func delete(_ design: WidgetDesign) {
        designs.removeAll { $0.id == design.id }
        commit()
    }

    private func commit() {
        WidgetDesigns.save(designs)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// A new design that starts out like `base`.
    static func copy(of base: WidgetDesign, name: String) -> WidgetDesign {
        var out = base
        out.id = UUID().uuidString
        out.name = name
        return out
    }
}

/// Settings → Widgets: every design, drawn with the rider's own numbers. Tap one to change it.
struct WidgetStudioView: View {
    @Environment(RideStore.self) private var store
    @State private var studio = WidgetStudio()
    @State private var editing: WidgetDesign?

    private struct DataKey: Equatable { var version: Int; var goal: Int }

    var body: some View {
        ScreenScroll {
            Button { editing = WidgetStudio.copy(of: .fallback, name: "My widget") } label: {
                Label("Create a widget", systemImage: "plus").frame(maxWidth: .infinity)
            }
            .buttonStyle(.pill)
            .accessibilityIdentifier("widget-create")

            if !studio.designs.isEmpty {
                section("My widgets", studio.designs) { editing = $0 }
            }
            section("Ready-made", WidgetDesign.presets) { editing = WidgetStudio.copy(of: $0, name: $0.name) }
            if studio.isSample {
                Text("Showing sample numbers. Yours appear once your rides sync.")
                    .font(AppFont.zoox(13.5, relativeTo: .footnote)).foregroundStyle(Palette.zooxDim)
            }

            Panel(title: "Put one on your iPhone") {
                InfoRow(symbol: "1.circle", title: "Touch and hold your Home Screen or Lock Screen", lines: 2)
                InfoRow(symbol: "2.circle", title: "Add a Zoox Stats widget in any size", lines: 2)
                InfoRow(symbol: "3.circle", title: "Touch and hold it, tap Edit Widget, then pick a design", lines: 2)
            }
        }
        .zooxPage("Widgets")
        .task(id: DataKey(version: store.version, goal: store.monthlyGoal)) { await studio.refresh(rides: store.rides, goal: store.monthlyGoal) }
        .sheet(item: $editing) { design in
            WidgetEditor(design: design, studio: studio).brandSheetStyle([.large])
        }
    }

    private func section(_ title: String, _ designs: [WidgetDesign], open: @escaping (WidgetDesign) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel(title: title)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)], spacing: 18) {
                ForEach(designs) { design in
                    Button { open(design) } label: {
                        VStack(spacing: 8) {
                            WidgetPreview(design: design, data: studio.data, size: .small)
                            Text(design.name).font(AppFont.zoox(15, relativeTo: .subheadline)).foregroundStyle(.primary).lineLimit(1)
                        }
                    }
                    .buttonStyle(PressScaleStyle())
                    .accessibilityElement(children: .ignore)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel("\(design.name) widget")
                    .accessibilityHint("Opens the editor")
                    .accessibilityIdentifier("widget-\(design.id)")
                }
            }
        }
    }
}

/// A design drawn the way iOS shows it, shrunk to fit the space it's given.
struct WidgetPreview: View {
    let design: WidgetDesign
    let data: WidgetData
    let size: WidgetSize
    @Environment(\.colorScheme) private var scheme

    /// Widget sizes on a 6.3-inch iPhone; the wide extra-large one is the iPad's.
    private var canvas: CGSize {
        switch size {
        case .small: CGSize(width: 170, height: 170)
        case .medium: CGSize(width: 364, height: 170)
        case .large: CGSize(width: 364, height: 382)
        case .extraLarge: CGSize(width: 715, height: 345)
        case .extraLargeTall: CGSize(width: 364, height: 594)
        case .circular: CGSize(width: 76, height: 76)
        case .rectangular: CGSize(width: 172, height: 76)
        case .inline: CGSize(width: 260, height: 26)
        }
    }

    var body: some View {
        Color.clear
            .aspectRatio(canvas.width / canvas.height, contentMode: .fit)
            .overlay {
                GeometryReader { geo in
                    face
                        .frame(width: canvas.width, height: canvas.height)
                        .scaleEffect(geo.size.width / canvas.width, anchor: .topLeading)
                }
            }
            // Lock Screen widgets are tiny, so don't blow them up to the full width.
            .frame(maxWidth: size.isAccessory ? canvas.width * 1.4 : canvas.width)
    }

    @ViewBuilder private var face: some View {
        if size.isAccessory {
            WidgetFace(design: design, data: data, size: size).foregroundStyle(.primary).font(.system(size: 15, weight: .semibold))
        } else {
            WidgetFace(design: design, data: data, size: size)
                .padding(16)
                .background(WidgetColors(design.theme, dark: scheme == .dark).background, in: .rect(cornerRadius: 26, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Palette.hairline, lineWidth: 1) }
        }
    }
}

/// Changes one design, with a live preview on top.
struct WidgetEditor: View {
    @State var design: WidgetDesign
    let studio: WidgetStudio
    @State private var size: WidgetSize = .medium
    @State private var confirmDelete = false
    @Environment(\.dismiss) private var dismiss

    private var isNew: Bool { !studio.designs.contains { $0.id == design.id } }
    private var trimmedName: String { design.name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: 0) {
            ZooxSheetHeader(title: isNew ? "New widget" : "Edit widget", closeId: "widget-close")
            preview
            ScrollView {
                VStack(alignment: .leading, spacing: 24) { controls }
                    .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .safeAreaInset(edge: .bottom) {
            Button(action: save) { Text("Save widget").frame(maxWidth: .infinity) }
                .buttonStyle(.pill)
                .disabled(trimmedName.isEmpty)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(Palette.canvas)
                .accessibilityIdentifier("widget-save")
        }
        .chartInspector()
        .alert("Delete this widget?", isPresented: $confirmDelete) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                studio.delete(design)
                dismiss()
            }
        } message: {
            Text("Any copy on your Home Screen or Lock Screen switches to Overview.")
        }
    }

    @ViewBuilder private func targets(_ plot: WidgetPlot) -> some View {
        let rides = studio.data.rides(in: design.period, now: Date())
        switch plot {
        case let .dots(plan):
            RideDotTargets(ids: rides.reversed().map(\.id), per: plan.perDot, rows: plan.rows, columns: plan.columns)
        case let .bars(bars):
            let unit = bars.first?.unit ?? .day
            let groups = Dictionary(grouping: rides) { ride in
                ride.localDay.flatMap { Calendar.current.dateInterval(of: unit, for: $0)?.start }
            }
            let points = bars.map { bar -> ChartPoint in
                let ids = groups[bar.start]?.map(\.id) ?? []
                switch unit {
                case .year: return ChartPoint(title: bar.start.formatted(.dateTime.year()), ids: ids)
                case .month: return ChartPoint(title: bar.start.formatted(.dateTime.month(.wide).year()), ids: ids)
                default: return .day(bar.start, ids: ids)
                }
            }
            ChartColumns(points: points)
        }
    }

    private var preview: some View {
        VStack(spacing: 14) {
            ZStack {
                if size.isAccessory {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(LinearGradient(colors: [Color(hex: 0x2B4C44), Color(hex: 0x14201D)], startPoint: .top, endPoint: .bottom))
                    WidgetPreview(design: design, data: studio.data, size: size).environment(\.colorScheme, .dark).padding(16)
                } else {
                    WidgetPreview(design: design, data: studio.data, size: size)
                }
            }
            .frame(height: 236)
            .overlayPreferenceValue(WidgetPlot.self) { value in
                if let (plot, anchor) = value, !studio.isSample {
                    GeometryReader { geo in
                        let bounds = geo[anchor]
                        targets(plot)
                            .frame(width: bounds.width, height: bounds.height)
                            .position(x: bounds.midX, y: bounds.midY)
                    }
                }
            }
            .accessibilityIdentifier("widget-preview")
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(WidgetSize.allCases) { s in
                        chip(s.title, on: size == s) { size = s }
                    }
                }
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.hidden)
        }
        .padding(.vertical, 14)
    }

    private func chip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptic.tick()
            withAnimation(.snappy(duration: 0.25)) { action() }
        } label: {
            Text(title)
                .font(AppFont.zoox(14.5, strong: true, relativeTo: .subheadline))
                .padding(.horizontal, 14).frame(height: 36)
                .foregroundStyle(on ? Palette.onInk : Palette.zooxDim)
                .background(on ? Palette.ink : Palette.card, in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: Controls

    @ViewBuilder private var controls: some View {
        block("Show") {
            PillSegments(selection: $design.layout, options: WidgetLayout.allCases.map { .init(value: $0, title: $0.title) })
        }
        if design.layout == .trips {
            placesPanel("Your most recent rides. Bigger sizes list more of them.")
        } else {
            statPicker
            if design.layout == .chart || design.layout == .dots || design.stats.contains(where: \.usesPeriod) {
                block("Time") {
                    PillSegments(selection: $design.period, options: WidgetPeriod.allCases.map { .init(value: $0, title: $0.shortTitle) })
                }
            }
        }
        if design.layout != .trips {
            placesPanel("Extra large widgets list your latest rides too.")
        }
        block("Color") {
            HStack(spacing: 0) {
                ForEach(WidgetTheme.allCases) { swatch($0) }
            }
            .padding(.vertical, 14)
            .cardSurface()
        }
        block("Name") {
            TextField("Widget name", text: $design.name)
                .font(AppFont.zoox(17, relativeTo: .body))
                .submitLabel(.done)
                .padding(.horizontal, 16).frame(height: 52)
                .cardSurface()
                .accessibilityIdentifier("widget-name")
        }
        if !isNew {
            Button("Delete widget", role: .destructive) { confirmDelete = true }
                .font(AppFont.zoox(16, strong: true, relativeTo: .body))
                .foregroundStyle(Palette.danger)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
    }

    private func placesPanel(_ footer: String) -> some View {
        Panel(footer: footer) {
            Toggle(isOn: $design.showsPlaces) {
                InfoRow(symbol: "mappin.and.ellipse", title: "Show places", subtitle: "Anyone who sees your screen can read them", lines: 2)
            }
            .tint(Palette.accent)
            .accessibilityIdentifier("widget-places")
        }
    }

    private func block(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(title: title)
            content()
        }
    }

    private var statPicker: some View {
        Panel(
            title: "Stats",
            footer: "Pick up to \(WidgetDesign.maxStats). They show in this order, and small sizes only fit the first few."
        ) {
            // Chosen ones first, in the order the widget shows them.
            ForEach(design.stats + WidgetStat.allCases.filter { !design.stats.contains($0) }) { stat in
                statRow(stat)
            }
        }
    }

    private func statRow(_ stat: WidgetStat) -> some View {
        let index = design.stats.firstIndex(of: stat)
        let r = studio.data.reading(stat, design.period, now: Date())
        let blocked = index == nil ? design.stats.count >= WidgetDesign.maxStats : design.stats.count == 1
        return HStack(spacing: 4) {
            Button {
                Haptic.tick()
                withAnimation(.snappy) {
                    if let index { design.stats.remove(at: index) } else { design.stats.append(stat) }
                }
            } label: {
                HStack(spacing: 10) {
                    InfoRow(symbol: stat.symbol, title: stat.title, value: r.value)
                    Image(systemName: index.map { "\($0 + 1).circle.fill" } ?? "circle")
                        .font(.system(size: 22))
                        .foregroundStyle(index == nil ? Palette.faint : Palette.accent)
                }
                .contentShape(.rect)
            }
            .buttonStyle(RowPressStyle())
            .disabled(blocked)
            .opacity(blocked && index == nil ? 0.45 : 1)
            .accessibilityLabel("\(stat.title), \(r.value) \(r.label)")
            .accessibilityAddTraits(index == nil ? [] : .isSelected)
            .accessibilityIdentifier("widget-stat-\(stat.rawValue)")
            if let index, index > 0 {
                Button {
                    Haptic.tick()
                    withAnimation(.snappy) { design.stats.swapAt(index, index - 1) }
                } label: {
                    Image(systemName: "arrow.up").font(.system(size: 14, weight: .bold)).foregroundStyle(Palette.zooxDim)
                        .frame(width: 36, height: 36).contentShape(.rect)
                }
                .buttonStyle(RowPressStyle())
                .accessibilityLabel("Move \(stat.title) up")
            } else {
                // Keeps the checkmarks in one column.
                Color.clear.frame(width: 36, height: 36)
            }
        }
    }

    private func swatch(_ theme: WidgetTheme) -> some View {
        let on = design.theme == theme
        return Button {
            Haptic.tick()
            withAnimation(.snappy) { design.theme = theme }
        } label: {
            VStack(spacing: 6) {
                Circle().fill(WidgetColors(theme, dark: false).background)
                    .overlay { Circle().strokeBorder(Palette.hairline, lineWidth: 1) }
                    .frame(width: 34, height: 34)
                    .padding(4)
                    .overlay { Circle().strokeBorder(on ? Palette.ink : .clear, lineWidth: 2) }
                Text(theme.title).font(AppFont.zoox(12.5, strong: on, relativeTo: .caption)).foregroundStyle(on ? .primary : Palette.zooxDim)
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(theme.title)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func save() {
        design.name = trimmedName
        studio.save(design)
        Haptic.celebrate()
        dismiss()
    }
}

private extension WidgetSize {
    var title: String {
        switch self {
        case .small: "Small"
        case .medium: "Medium"
        case .large: "Large"
        case .extraLargeTall: "Extra large"
        case .extraLarge: "iPad wide"
        case .circular: "Lock circle"
        case .rectangular: "Lock wide"
        case .inline: "Lock line"
        }
    }
}
