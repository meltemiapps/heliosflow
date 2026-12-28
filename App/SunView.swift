// SPDX-License-Identifier: GPL-3.0-or-later
import Charts
import SolarCore
import SwiftUI

struct SunView: View {
    @Environment(Studio.self) private var studio
    @State private var locator = Locator()
    @State private var month = Calendar.current.component(.month, from: .now) - 1

    var body: some View {
        @Bindable var studio = studio
        let site = studio.design.site, region = studio.design.regionInfo, climate = Climate.at(latitude: site.latitude, longitude: site.longitude)
        Page(title: "GPS & Sun") {
            Card(title: "Location", icon: "location") {
                Button { locator.locate { studio.design.move(latitude: $0, longitude: $1, region: nil) } } label: { if locator.busy { ProgressView().controlSize(.small) } else { Label("Use my location", systemImage: "location.fill") } }
                    .buttonStyle(.glassProminent).foregroundStyle(Theme.deep).disabled(locator.busy)
                if let p = locator.problem { Text(p).font(.subheadline).foregroundStyle(Theme.alert) }
                Fields {
                    NumberField("Latitude (south is negative)", Binding(get: { site.latitude }, set: { if $0 != site.latitude { studio.design.move(latitude: $0, longitude: site.longitude, region: nil) } }), unit: "°", in: -90...90, digits: 4)
                    NumberField("Longitude (west is negative)", Binding(get: { site.longitude }, set: { if $0 != site.longitude { studio.design.move(latitude: site.latitude, longitude: $0, region: nil) } }), unit: "°", in: -180...180, digits: 4)
                }
                Note("Your position stays on this device.")
            }
            Card(title: "Local supply and rules", icon: "powerplug") {
                Choice("Country", selection: Binding(get: { site.region }, set: { studio.design.setRegion(.named($0)) })) { ForEach(Region.all) { Text($0.name).tag($0.iso) } }
                Row("Voltage and frequency", region.iso == "JP" ? "\(region.volts)/\(region.highVolts ?? 200) V, \(region.frequency(longitude: site.longitude)) Hz here" : region.supply)
                if !region.plugs.isEmpty { Row("Plug types", region.plugs.map(String.init).joined(separator: ", ")) }
                Row("Wiring rules", region.standard)
                Note("The country is guessed from a small offline map, so check it near a border. Voltages can differ within a country.")
            }
            Card(title: "Sun hours by month", icon: "chart.bar") {
                Chart {
                    ForEach(0..<12, id: \.self) { m in
                        BarMark(x: .value("Month", Calendar.current.shortMonthSymbols[m]), y: .value("Sun hours", studio.report.sunHours[m]))
                            .foregroundStyle(studio.report.sunHours[m] == studio.report.sunHours.min() ? Theme.amber : Theme.cyan).cornerRadius(3)
                            .accessibilityLabel(Calendar.current.monthSymbols[m]).accessibilityValue("\(num(studio.report.sunHours[m])) hours")
                    }
                }
                .chartYAxis { AxisMarks { AxisGridLine().foregroundStyle(.white.opacity(0.15)); AxisValueLabel().foregroundStyle(Theme.soft) } }
                .chartXAxis { AxisMarks { v in AxisValueLabel { if let s = v.as(String.self) { Text(s.prefix(1)) } }.foregroundStyle(Theme.soft) } }
                .frame(height: 180)
                Row("Darkest month", "\(num(studio.report.sunHours.min() ?? 0, 2)) h a day"); Row("Yearly average", "\(num(Sun.yearlyMean(studio.report.sunHours), 2)) h a day")
                Note("Hours of full sun (1,000 W/m²) on your tilted panels, from NASA POWER averages for 2001 to 2025. Local shade and hills are not included.")
            }
        } right: {
            TiltCard(climate: climate)
            Card(title: "Sun path", icon: "sun.horizon") {
                Choice("Month", selection: $month) { ForEach(0..<12, id: \.self) { Text(Calendar.current.monthSymbols[$0]).tag($0) } }
                SunPath(latitude: site.latitude, day: Sun.meanDay[month]).frame(height: 170)
                let day = Sun.meanDay[month]
                Row("Height at noon", "\(num(max(0, Sun.position(latitude: site.latitude, day: day, solarHour: 12).elevation), 0))°"); Row("Daylight", "\(num(Sun.dayLength(latitude: site.latitude, day: day))) hours")
            }
            #if os(iOS)
            if locator.hasCompass { CompassCard(locator: locator, target: site.azimuth) }
            #endif
            Card(title: "Design temperatures", icon: "thermometer.medium") {
                Row("Coldest hour", "\(num(climate.minTemp, 0)) °C"); Row("Hottest hour", "\(num(climate.maxTemp, 0)) °C")
                Note("Extremes for 2001 to 2025 in an area of about 100 km. Mountain sites can be colder: change the temperatures in the calculator.")
            }
        }
        .foregroundStyle(Theme.ink)
    }
}

struct TiltCard: View {
    @Environment(Studio.self) private var studio
    let climate: Climate
    @State private var best: Sun.Tilts?
    var body: some View {
        @Bindable var studio = studio
        let site = studio.design.site
        Card(title: "Panel tilt and direction", icon: "angle") {
            if let best {
                Row("Face", facing(Sun.bestAzimuth(latitude: site.latitude)))
                tilt("Best over the year", best.year); tilt("Best for the darkest month", best.darkest); tilt("Summer half-year", best.summer); tilt("Winter half-year", best.winter)
            }
            Divider()
            LabeledContent("Tilt") { Slider(value: $studio.design.site.tilt, in: 0...90, step: 1).accessibilityValue("\(num(site.tilt, 0)) degrees"); Text("\(num(site.tilt, 0))°").monospacedDigit().frame(width: 44, alignment: .trailing) }
            LabeledContent("Direction") { Slider(value: $studio.design.site.azimuth, in: 0...355, step: 5).accessibilityValue(facing(site.azimuth)); Text("\(num(site.azimuth, 0))°").monospacedDigit().frame(width: 44, alignment: .trailing) }
            Row("Panels face", facing(site.azimuth)); Row("Yearly average", "\(num(Sun.yearlyMean(studio.report.sunHours), 2)) sun hours")
            Note("Directions are from true north, not magnetic north.")
        }
        .onChange(of: climate, initial: true) { best = Sun.bestTilts(horizontal: climate.horizontal, latitude: site.latitude) }
        .onChange(of: site.latitude) { best = Sun.bestTilts(horizontal: climate.horizontal, latitude: site.latitude) }
    }
    private func tilt(_ name: String, _ v: Double) -> some View {
        HStack { Text(name).foregroundStyle(Theme.soft); Spacer(); Button("\(num(v, 0))°") { studio.design.site.tilt = v; studio.design.site.azimuth = Sun.bestAzimuth(latitude: studio.design.site.latitude) }.buttonStyle(.glass).accessibilityLabel("Use \(num(v, 0)) degrees, \(name)") }
    }
}

struct SunPath: View {
    let latitude: Double, day: Int
    var body: some View {
        Canvas { c, size in
            let ground = size.height - 18, k = (ground - 8) / 90
            func point(_ h: Double) -> CGPoint { CGPoint(x: size.width * h / 24, y: ground - max(0, Sun.position(latitude: latitude, day: day, solarHour: h).elevation) * k) }
            var arc = Path(); arc.move(to: CGPoint(x: 0, y: ground)); for i in 0...96 { arc.addLine(to: point(Double(i) / 4)) }; arc.addLine(to: CGPoint(x: size.width, y: ground))
            c.fill(arc, with: .linearGradient(Gradient(colors: [Theme.amber.opacity(0.35), .clear]), startPoint: .zero, endPoint: CGPoint(x: 0, y: ground)))
            c.stroke(arc, with: .color(Theme.amber), lineWidth: 2.5)
            c.stroke(Path { $0.move(to: CGPoint(x: 0, y: ground)); $0.addLine(to: CGPoint(x: size.width, y: ground)) }, with: .color(Theme.soft), lineWidth: 1)
            let noon = point(12); c.fill(Path(ellipseIn: CGRect(x: noon.x - 8, y: noon.y - 8, width: 16, height: 16)), with: .color(Theme.amber))
            for h in [6, 12, 18] { c.draw(Text("\(h):00").font(.caption2).foregroundStyle(Theme.soft), at: CGPoint(x: size.width * Double(h) / 24, y: size.height - 7)) }
        }
        .accessibilityLabel("Height of the sun through the day")
    }
}

#if os(iOS)
struct CompassCard: View {
    let locator: Locator, target: Double
    var body: some View {
        Card(title: "Compass", icon: "location.north.line") {
            if let h = locator.heading {
                let off = (target - h + 540).truncatingRemainder(dividingBy: 360) - 180
                ZStack {
                    Circle().stroke(Theme.soft.opacity(0.5), lineWidth: 2)
                    Text("N").font(.headline).offset(y: -62).rotationEffect(.degrees(-h))
                    Image(systemName: "arrow.up").font(.system(size: 54, weight: .semibold)).foregroundStyle(abs(off) < 5 ? Theme.ok : Theme.amber).rotationEffect(.degrees(off))
                }
                .frame(width: 150, height: 150).frame(maxWidth: .infinity).accessibilityHidden(true)
                Text(abs(off) < 5 ? "You are facing the panel direction." : "Turn \(num(abs(off), 0))° to the \(off > 0 ? "right" : "left").").frame(maxWidth: .infinity).fontWeight(.medium)
            } else { Text("Waiting for true north. This needs location access; keep the device flat and away from metal.").foregroundStyle(Theme.soft) }
        }
        .onAppear { locator.startCompass() }.onDisappear { locator.stopCompass() }
    }
}
#endif
