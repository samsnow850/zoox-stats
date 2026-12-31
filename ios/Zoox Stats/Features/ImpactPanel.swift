import SwiftUI

/// What these miles would have cost in your own car, and the CO2 an electric Zoox saved.
struct ImpactPanel: View {
    let miles: Double
    let rides: Int
    var spentCents: Int?
    var freeRides = 0
    var freeValueCents = 0

    var body: some View {
        let s = Impact.summary(miles: miles, rides: rides)
        let carTotal = s.carCostCents + s.parkingCents
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(title: "Cost and carbon")
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .top, spacing: 12) {
                    metric(symbol: "car.side.fill", tint: Palette.money, value: Fmt.money(carTotal), label: "in your own car")
                    metric(symbol: "leaf.fill", tint: Palette.distance, value: Impact.kg(s.co2SavedKg), label: "CO2 saved")
                }
                VStack(alignment: .leading, spacing: 10) {
                    line("Car costs (\(Fmt.int(Impact.carCentsPerMile))¢ a mile)", Fmt.money(s.carCostCents))
                    line("Parking (\(Fmt.money(Impact.parkingCentsPerRide)) a trip)", Fmt.money(s.parkingCents))
                    if let spentCents { line("Paid for Zoox rides", Fmt.money(spentCents)) }
                    if freeRides > 0 { line("\(Fmt.int(freeRides)) free \(freeRides == 1 ? "ride" : "rides") would have cost", "≈ \(Fmt.money(freeValueCents))") }
                    line("Gas car would emit", Impact.kg(s.gasCo2Kg))
                    line("Gas not burned", "\(Fmt.int(s.gallonsSaved)) gal")
                }
                if s.treeYears >= 0.1 {
                    HStack(spacing: 10) {
                        Image(systemName: "tree.fill").foregroundStyle(Palette.distance)
                        Text("Like \(s.treeYears >= 10 ? Fmt.int(s.treeYears) : Fmt.fixed(s.treeYears, 1)) trees soaking up CO2 for a year.")
                            .font(AppFont.zoox(15, relativeTo: .subheadline))
                    }
                }
                Text("Estimates: AAA's average cost of owning a car, EPA's average gas car, an electric Zoox on the US grid, and Zoox's Las Vegas prices for free rides.")
                    .font(AppFont.zoox(12.5, relativeTo: .caption)).foregroundStyle(Palette.faint)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface()
        }
    }

    private func metric(symbol: String, tint: Color, value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            IconChip(symbol: symbol, tint: tint, size: 30)
            StatValueText(label: label, value: value).font(AppFont.display(32)).lineLimit(1).minimumScaleFactor(0.5)
            Text(label).font(.system(size: 11, weight: .semibold)).tracking(1).textCase(.uppercase).foregroundStyle(Palette.zooxDim)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func line(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).font(AppFont.zoox(15, relativeTo: .subheadline)).foregroundStyle(Palette.zooxDim)
            Spacer()
            StatValueText(label: label, value: value).font(AppFont.zoox(15, relativeTo: .subheadline).monospacedDigit())
        }
    }
}
