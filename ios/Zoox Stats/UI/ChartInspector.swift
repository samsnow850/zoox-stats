import SwiftUI

/// Resolve only the requested day for long time series. Comparisons can
/// return two readings at the same x position.
struct ChartSelection: Identifiable {
    let id = UUID()
    let count: Int
    let start: Int
    let readings: (Int) -> [ChartPoint]

    init(count: Int, start: Int, readings: @escaping (Int) -> [ChartPoint]) {
        self.count = count
        self.start = start
        self.readings = readings
    }

    init(_ points: [ChartPoint], at index: Int) {
        self.init(count: points.count, start: index) { [points[$0]] }
    }
}

extension EnvironmentValues {
    @Entry var inspectChart: Binding<ChartSelection?>?
}

extension View {
    func chartInspector() -> some View { modifier(ChartPresenter()) }

    /// The entire column responds, even above a short bar or an empty day.
    func chartColumns(_ points: [ChartPoint]) -> some View {
        overlay { ChartColumns(points: points) }
    }
}

private struct ChartPresenter: ViewModifier {
    @State private var selection: ChartSelection?

    func body(content: Content) -> some View {
        content
            .environment(\.inspectChart, $selection)
            .sheet(item: $selection) { ChartDetails(selection: $0) }
    }
}

struct ChartColumns: View {
    let points: [ChartPoint]
    var range: Range<Int>?
    @Environment(\.inspectChart) private var inspect

    var body: some View {
        if let inspect {
            HStack(spacing: 0) {
                ForEach(range ?? points.indices, id: \.self) { i in
                    if points.indices.contains(i) {
                        Button { inspect.wrappedValue = ChartSelection(points, at: i) } label: {
                            Color.clear.contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(points[i].title), \(Fmt.rides(points[i].ids.count))")
                        .accessibilityHint("Show chart details")
                    } else {
                        Color.clear
                    }
                }
            }
        }
    }
}

private struct ActiveDays: Hashable {
    let points: [ChartPoint]
}

struct ChartDetails: View {
    let selection: ChartSelection
    @State private var path = NavigationPath()
    @State private var height: PresentationDetent = .medium

    var body: some View {
        NavigationStack(path: $path) {
            ChartReadout(selection: selection)
                .navigationDestination(for: ActiveDays.self) { days in
                    ChartReadout(selection: ChartSelection(days.points, at: days.points.count - 1))
                }
                .withRoutes()
        }
        .onChange(of: path) { _, path in
            if !path.isEmpty { height = .large }
        }
        .presentationDetents([.medium, .large], selection: $height)
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.zooxPage)
    }
}

private struct ChartReadout: View {
    let selection: ChartSelection
    @Environment(\.dismiss) private var dismiss
    @State private var index: Int

    init(selection: ChartSelection) {
        self.selection = selection
        _index = State(initialValue: selection.start)
    }

    var body: some View {
        let readings = selection.readings(index)
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                step(-1)
                Text(readings.count == 1 ? readings[0].title : "Period comparison")
                    .font(.zooxHeading).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity).accessibilityAddTraits(.isHeader)
                step(1)
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            ZooxRule()
            ScrollView {
                VStack(spacing: 16) {
                    ForEach(readings.indices, id: \.self) { i in
                        if i > 0 { ZooxRule() }
                        if let period = readings[i].comparison {
                            comparison(readings[i], period: period, showsDate: readings.count > 1)
                        } else {
                            ChartSummary(point: readings[i])
                        }
                    }
                }
                .padding(20)
            }
            .id(index)
        }
        .background(Palette.zooxPage.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
    }

    private func comparison(_ point: ChartPoint, period: Compare.Period, showsDate: Bool) -> some View {
        VStack(spacing: 6) {
            if showsDate {
                Text(point.title).font(.zooxHeading)
            }
            Text(point.context ?? "").font(.zooxBody.monospacedDigit())
            let count = Fmt.rides(point.ids.count)
            let daily = period == .year ? "\(count) that month" : "\(count) that day"
            if point.ids.isEmpty {
                Text(daily).font(.zooxSmall).foregroundStyle(Palette.zooxDim)
            } else {
                NavigationLink(value: Route.trips(title: point.title, ids: point.ids)) {
                    HStack {
                        Text(daily).font(.zooxBody)
                        ZooxChevron()
                    }
                    .frame(minHeight: 40)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func step(_ offset: Int) -> some View {
        Button { index += offset } label: {
            Image(systemName: offset < 0 ? "chevron.left" : "chevron.right")
                .frame(width: 44, height: 44).contentShape(.rect)
        }
        .accessibilityLabel(offset < 0 ? "Previous value" : "Next value")
        .disabled(!(0 ..< selection.count).contains(index + offset))
    }
}

private struct ChartSummary: View {
    let point: ChartPoint
    @Environment(RideStore.self) private var store

    var body: some View {
        let ids = Set(point.ids)
        let rides = store.rides.filter { ids.contains($0.id) }
        VStack(spacing: 14) {
            VStack(spacing: 4) {
                RollingNumberText(metric: .row(section: "Chart", label: "Rides"),
                                  text: point.context == nil ? Fmt.rides(rides.count) : "\(Fmt.rides(rides.count)) that day")
                    .font(AppFont.zoox(34, strong: true, relativeTo: .title).monospacedDigit())
                if let context = point.context {
                    Text(context).font(.zooxSmall).foregroundStyle(Palette.zooxDim).multilineTextAlignment(.center)
                }
            }
            if !rides.isEmpty {
                let stats = Stats.compute(rides, year: nil)
                let days = Dictionary(grouping: rides, by: Stats.localDay).compactMap { day, group in
                    day.map { ($0, group.map(\.id)) }
                }.sorted { $0.0 < $1.0 }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 20) { metrics(stats) }.fixedSize()
                    VStack(spacing: 10) { metrics(stats) }
                }
                let destination = rides.count == 1 ? Route.ride(rides[0].id) : .trips(title: point.title, ids: point.ids)
                NavigationLink(value: destination) {
                    Text(rides.count == 1 ? "View ride" : "View rides").frame(maxWidth: .infinity)
                }
                .buttonStyle(.pill)
                if days.count > 1 {
                    let points = days.map { ChartPoint.day($0.0, ids: $0.1) }
                    NavigationLink(value: ActiveDays(points: points)) {
                        Label("Browse \(days.count) active days", systemImage: "calendar")
                            .font(.zooxBody).frame(minHeight: 40)
                    }
                } else if let day = days.first?.0, point.title != Fmt.dateLong(day) {
                    Text(Fmt.dateLong(day)).font(.zooxSmall).foregroundStyle(Palette.zooxDim)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private func metrics(_ s: WrappedStats) -> some View {
        if s.avgMiles != nil {
            metric("Distance", (s.estimatedMilesRides > 0 ? "≈ " : "") + Fmt.miles(s.totalMiles))
        }
        if s.avgMinutes != nil {
            metric("Ride time", (s.estimatedMinutesRides > 0 ? "≈ " : "") + Fmt.duration(s.totalMinutes))
        }
        if let spend = s.totalSpendCents {
            metric(s.spendKnownRides < s.rideCount ? "Known fares" : "Paid", Fmt.money(spend))
        }
    }

    private func metric(_ label: String, _ value: String) -> some View {
        VStack(spacing: 4) {
            Text(label).font(.zooxSmall).foregroundStyle(Palette.zooxDim)
            RollingNumberText(metric: .row(section: "Chart", label: label), text: value).font(.zooxBody.monospacedDigit())
        }
        .accessibilityElement(children: .combine)
    }
}

/// ChartProxy uses coordinates relative to the plot, excluding the axes.
struct PlotTapArea: View {
    let plot: Anchor<CGRect>?
    let label: String
    let selection: (CGFloat) -> ChartSelection?
    @Environment(\.inspectChart) private var inspect

    var body: some View {
        GeometryReader { geo in
            if let plot, let inspect {
                let frame = geo[plot]
                Color.clear
                    .contentShape(.rect)
                    .frame(width: frame.width, height: frame.height)
                    .onTapGesture { point in inspect.wrappedValue = selection(point.x) }
                    .accessibilityElement()
                    .accessibilityLabel(label)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { inspect.wrappedValue = selection(frame.width / 2) }
                    .position(x: frame.midX, y: frame.midY)
            }
        }
    }
}

struct RideDotTargets: View {
    let ids: [String]
    let per: Int
    let rows: Int
    let columns: Int

    var body: some View {
        let points = stride(from: 0, to: ids.count, by: per).map { i in
            let end = min(i + per, ids.count)
            let title = end == i + 1 ? "Ride \(i + 1)" : "Rides \(i + 1)–\(end)"
            return ChartPoint(title: title, ids: Array(ids[i ..< end]))
        }
        VStack(spacing: 0) {
            ForEach(0 ..< rows, id: \.self) { row in
                ChartColumns(points: points, range: (row * columns) ..< ((row + 1) * columns))
            }
        }
    }
}
