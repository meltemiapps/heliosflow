// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// Safety parts that can be fitted or left out in the circuit.
public enum Protection: String, Codable, CaseIterable, Sendable, Identifiable {
    case pvIsolator, stringFuses, pvSPD, controllerBreaker, batteryFuse, batteryIsolator, precharge, bms, acBreaker, rcd, acSPD, earthing
    public var id: String { rawValue }
}

public struct Controller: Codable, Hashable, Sendable {
    public var maxPVVolts: Double
    public var maxPVAmps: Double
    public var maxChargeAmps: Double
    public var count: Int
    public init(maxPVVolts: Double, maxPVAmps: Double, maxChargeAmps: Double, count: Int) {
        self.maxPVVolts = maxPVVolts; self.maxPVAmps = maxPVAmps; self.maxChargeAmps = maxChargeAmps; self.count = count
    }
}
public struct Inverter: Codable, Hashable, Sendable {
    public var watts: Double
    public var surgeWatts: Double
    public var efficiency: Double
    /// Input capacitors, from the data sheet or the manufacturer.
    public var microfarads: Double
    /// Two-line output, such as 120/240 V.
    public var splitPhase: Bool
    public init(watts: Double, surgeWatts: Double, efficiency: Double, microfarads: Double, splitPhase: Bool) {
        self.watts = watts; self.surgeWatts = surgeWatts; self.efficiency = efficiency; self.microfarads = microfarads; self.splitPhase = splitPhase
    }
}
public struct Site: Codable, Hashable, Sendable {
    public var latitude: Double
    public var longitude: Double
    public var region: String
    public var tilt: Double
    public var azimuth: Double
    public var minTemp: Double
    public var maxTemp: Double
    /// Temperature around the cables, such as a loft or a roof space.
    public var cableTemp: Double
}
/// One-way cable lengths in metres.
public struct Runs: Codable, Hashable, Sendable {
    public var pv: Double
    public var controller: Double
    public var inverter: Double
    public var ac: Double
}

public struct SystemDesign: Codable, Hashable, Sendable {
    public var format = 1
    public var name: String
    public var loads: [Load]
    public var systemVolts: Int
    public var chemistry: Chemistry
    public var battery: BatteryUnit
    public var batteryStrings: Int
    public var autonomyDays: Double
    public var panel: Panel
    public var panelCount: Int
    public var panelsInSeries: Int
    public var controller: Controller
    public var inverter: Inverter
    public var site: Site
    public var runs: Runs
    public var wires: WireSystem
    /// Array output after heat, dirt, wiring and controller losses, as a share of the label.
    public var systemEfficiency: Double
    /// Size the array for the darkest month instead of the yearly average.
    public var darkestMonth: Bool
    public var prechargeAmps: Double
    public var fitted: Set<Protection>

    /// The example the app opens with: a small house near Athens.
    public static var example: SystemDesign {
        var d = SystemDesign(
            name: "Example house",
            loads: [Load(name: "Fridge freezer", watts: 100, hoursPerDay: 10, surge: 5), Load(name: "LED lights", watts: 9, quantity: 10, hoursPerDay: 5),
                    Load(name: "Water pump", watts: 750, hoursPerDay: 1, surge: 3), Load(name: "Laptops", watts: 60, quantity: 2, hoursPerDay: 6),
                    Load(name: "Washing machine", watts: 500, hoursPerDay: 1, surge: 3), Load(name: "Internet router", watts: 12, hoursPerDay: 24, isDC: true)],
            systemVolts: 48, chemistry: .lifepo4, battery: BatteryUnit(volts: 48, ampHours: 100), batteryStrings: 3, autonomyDays: 2,
            panel: Panel(watts: 450, voc: 49.5, vmp: 41.5, isc: 11.6, imp: 10.85), panelCount: 8, panelsInSeries: 4,
            controller: Controller(maxPVVolts: 250, maxPVAmps: 70, maxChargeAmps: 100, count: 1),
            inverter: Inverter(watts: 5000, surgeWatts: 9000, efficiency: 0.93, microfarads: 20000, splitPhase: false),
            site: Site(latitude: 37.98, longitude: 23.73, region: "GR", tilt: 30, azimuth: 180, minTemp: -4, maxTemp: 43, cableTemp: 40),
            runs: Runs(pv: 15, controller: 2, inverter: 1.5, ac: 10), wires: .metric, systemEfficiency: 0.77, darkestMonth: true, prechargeAmps: 5,
            fitted: Set(Protection.allCases))
        d.move(latitude: 37.98, longitude: 23.73, region: nil)
        return d
    }

    /// Changes the place and everything that follows from it: country rules, best tilt, direction and design temperatures.
    public mutating func move(latitude: Double, longitude: Double, region iso: String?) {
        let lat = min(90, max(-90, latitude)), lon = min(180, max(-180, longitude))
        let c = Climate.at(latitude: lat, longitude: lon), r = iso.map(Region.named) ?? Region.at(latitude: lat, longitude: lon) ?? .other
        let t = Sun.bestTilts(horizontal: c.horizontal, latitude: lat)
        site.latitude = lat; site.longitude = lon; site.minTemp = c.minTemp; site.maxTemp = c.maxTemp
        site.azimuth = Sun.bestAzimuth(latitude: lat); site.tilt = darkestMonth ? t.darkest : t.year
        setRegion(r)
    }
    public mutating func setRegion(_ r: Region) {
        site.region = r.iso; wires = r.wireSystem; inverter.splitPhase = r.family == .nec && r.highVolts != nil
    }
    /// A first design for these appliances at this place, with the calculated sizes.
    public static func starter(loads: [Load], latitude: Double, longitude: Double) -> SystemDesign {
        var d = example
        d.name = "My system"; d.loads = loads
        d.move(latitude: latitude, longitude: longitude, region: nil); d.applyRecommendations()
        return d
    }
    /// Sets panels, strings, batteries, inverter and controllers to the calculated sizes.
    public mutating func applyRecommendations() {
        let peak = LoadSummary(loads, inverterEfficiency: inverter.efficiency)
        let inverters: [Double] = [500, 1000, 1500, 2000, 3000, 4000, 5000, 6000, 8000, 10000, 12000, 15000, 20000]
        inverter.watts = inverters.first { $0 >= peak.acWatts * 1.25 && $0 * 1.8 >= peak.surgeWatts } ?? (peak.acWatts * 1.25 / 1000).rounded(.up) * 1000
        inverter.surgeWatts = max(inverter.watts * 1.8, peak.surgeWatts)
        systemVolts = BatterySizing.suggestedSystemVoltage(peakWatts: inverter.watts, dailyWh: peak.batteryWh)
        if BatterySizing.series(unit: battery, system: systemVolts) == 0 { battery = BatteryUnit(volts: chemistry == .lifepo4 ? systemVolts : 12, ampHours: battery.ampHours) }
        batteryStrings = max(1, BatterySizing.requiredParallel(dailyWh: peak.batteryWh, days: autonomyDays, chemistry: chemistry, unit: battery, system: systemVolts))
        let low = PVSizing.minSeries(panel, maxTemp: site.maxTemp, chargeVolts: chemistry.chargeVolts(systemVolts))
        var high = PVSizing.maxSeries(panel, minTemp: site.minTemp, controllerVolts: controller.maxPVVolts)
        if high < low { controller.maxPVVolts = [100, 150, 250, 450, 600].first { PVSizing.maxSeries(panel, minTemp: site.minTemp, controllerVolts: $0) >= low } ?? 600
            high = PVSizing.maxSeries(panel, minTemp: site.minTemp, controllerVolts: controller.maxPVVolts) }
        panelsInSeries = max(1, max(low, high))
        let watts = evaluate().requiredArrayWatts
        let needed = max(1, Int((watts / max(1, panel.watts) - 1e-9).rounded(.up)))
        if needed < panelsInSeries { panelsInSeries = max(low, needed) }
        panelCount = Int((Double(needed) / Double(panelsInSeries)).rounded(.up)) * panelsInSeries
        let strings = panelCount / panelsInSeries, charge = Double(panelCount) * panel.watts / chemistry.nominalVolts(systemVolts)
        let perVolt = max(1, Int((controller.maxPVAmps / max(0.1, PVSizing.maxCurrent(panel, parallel: 1))).rounded(.down)))
        controller.count = max(1, max(Int((charge / max(1, controller.maxChargeAmps) - 1e-9).rounded(.up)), Int((Double(strings) / Double(perVolt)).rounded(.up))))
    }
}

public struct Finding: Codable, Hashable, Sendable, Identifiable {
    public enum Level: String, Codable, Sendable { case ok, warning, danger }
    public var id: String
    public var level: Level
    public var title: String
    public var detail: String
    /// Part of the wiring rules to read, or empty.
    public var reference: String
}

/// Everything the calculators work out from a design.
public struct Report: Codable, Hashable, Sendable {
    public var load: LoadSummary
    public var bank: BatteryBank
    public var requiredBatteryWh: Double
    public var requiredStrings: Int
    public var autonomyDays: Double
    public var sunHours: [Double]
    public var designSunHours: Double
    public var arrayWatts: Double
    public var requiredArrayWatts: Double
    public var requiredPanels: Int
    /// Energy the array puts into the battery on an average day, per month.
    public var productionWh: [Double]
    public var designProductionWh: Double
    public var strings: Int
    public var stringsPerController: Int
    public var coldVoc: Double
    public var necTableVoc: Double
    public var hotVmp: Double
    public var maxSeries: Int
    public var minSeries: Int
    public var pvMaxAmps: Double
    public var chargeAmps: Double
    public var inverterAmps: Double
    public var acVolts: Double
    public var acAmps: Double
    public var requiredInverterWatts: Double
    public var surgeMargin: Double
    public var stringFuse: Double
    public var pvCable: CableResult
    public var controllerCable: CableResult
    public var inverterCable: CableResult
    public var acCable: CableResult
    public var precharge: Precharge
    public var sizing: [Finding]
    public var protection: [Finding]

    public var problems: Int { (sizing + protection).filter { $0.level != .ok }.count }
    public var dangers: Int { (sizing + protection).filter { $0.level == .danger }.count }
}

/// Short number without locale rules: at most `digits` decimals, no trailing zeros.
public func num(_ x: Double, _ digits: Int = 1) -> String {
    guard x.isFinite else { return "0" }
    var s = String(format: "%.\(digits)f", x)
    if s.contains(".") { while s.hasSuffix("0") { s.removeLast() }; if s.hasSuffix(".") { s.removeLast() } }
    return s == "-0" ? "0" : s
}

struct Rules: Codable {
    struct Part: Codable { var id: String; var name: String; var missing: String; var absent: String; var level: String; var topic: String }
    var parts: [Part]
    var topics: [String: [String: String]]
    static let shared: Rules = Bundled.json("rules")
    func reference(_ topic: String, _ f: Region.Family) -> String { topics[topic]?[f.rawValue] ?? "" }
}

extension Protection {
    public var name: String { Rules.shared.parts.first { $0.id == rawValue }?.name ?? rawValue }
    /// Short label for a drawing without this part.
    var absent: String { Rules.shared.parts.first { $0.id == rawValue }?.absent ?? rawValue }
}

extension SystemDesign {
    public var regionInfo: Region { Region.named(site.region) }

    public func evaluate() -> Report {
        let region = regionInfo, load = LoadSummary(loads, inverterEfficiency: inverter.efficiency)
        let bank = BatteryBank(unit: battery, parallel: batteryStrings, system: systemVolts, chemistry: chemistry)
        let nominal = chemistry.nominalVolts(systemVolts), charge = chemistry.chargeVolts(systemVolts), low = chemistry.lowVolts(systemVolts)
        let climate = Climate.at(latitude: site.latitude, longitude: site.longitude)
        let sun = Sun.monthly(horizontal: climate.horizontal, latitude: site.latitude, tilt: site.tilt, azimuth: site.azimuth)
        let designSun = darkestMonth ? sun.min()! : Sun.yearlyMean(sun)
        let arrayWatts = Double(panelCount) * panel.watts, yield = systemEfficiency * chemistry.roundTripEfficiency
        let needWatts = PVSizing.requiredWatts(dailyWh: load.batteryWh, sunHours: designSun, systemEfficiency: systemEfficiency, chemistry: chemistry)
        let series = max(1, panelsInSeries), strings = panelCount / series, controllers = max(1, controller.count)
        let perController = strings > 0 ? (strings + controllers - 1) / controllers : 0
        let cold = PVSizing.coldVoc(panel, minTemp: site.minTemp) * Double(series), hot = PVSizing.hotVmp(panel, maxTemp: site.maxTemp) * Double(series)
        let pvAmps = PVSizing.maxCurrent(panel, parallel: perController)
        let chargeAll = arrayWatts / nominal, chargeEach = min(chargeAll / Double(controllers), controller.maxChargeAmps)
        let invAmps = inverter.watts / (low * min(1, max(0.5, inverter.efficiency)))
        let acVolts = Double(inverter.splitPhase ? region.highVolts ?? region.volts : region.volts), acAmps = inverter.watts / acVolts
        func cable(_ a: Double, _ drop: Double?, _ v: Double, _ m: Double, _ limit: Double) -> CableResult {
            Cables.size(amps: a, dropAmps: drop, volts: v, oneWayMetres: m, dropLimitPercent: limit, ambient: site.cableTemp, system: wires)
        }
        let pvCable = cable(pvAmps, panel.imp * Double(perController), panel.vmp * Double(series), runs.pv, 3)
        let ctrlCable = cable(chargeEach, nil, nominal, runs.controller, 2), invCable = cable(invAmps, nil, nominal, runs.inverter, 2), acCable = cable(acAmps, nil, acVolts, runs.ac, 3)
        let pre = Precharge(volts: charge, microfarads: inverter.microfarads, maxAmps: prechargeAmps)
        let maxS = PVSizing.maxSeries(panel, minTemp: site.minTemp, controllerVolts: controller.maxPVVolts)
        let minS = PVSizing.minSeries(panel, maxTemp: site.maxTemp, chargeVolts: charge)
        let autonomy = load.batteryWh > 0 ? bank.usableWh / load.batteryWh : 0
        let production = sun.map { arrayWatts * $0 * yield }

        var s: [Finding] = []
        func ref(_ topic: String) -> String { Rules.shared.reference(topic, region.family) }
        func check(_ id: String, _ level: Finding.Level, _ title: String, _ detail: String, _ topic: String = "") {
            s.append(Finding(id: id, level: level, title: title, detail: detail, reference: topic.isEmpty ? "" : ref(topic)))
        }
        check("coldVoc", cold <= controller.maxPVVolts ? .ok : .danger, "Cold-weather panel voltage",
              "\(series) in series reach \(num(cold)) V at \(num(site.minTemp)) °C. The controller limit is \(num(controller.maxPVVolts)) V, so at most \(maxS) in series.", "voc")
        check("hotVmp", series >= minS ? .ok : .warning, "Hot-weather charging voltage",
              "The string gives \(num(hot)) V on the hottest day and needs \(num(charge + 5)) V, so at least \(minS) in series.")
        check("strings", panelCount % series == 0 && panelCount > 0 ? .ok : .warning, "Equal strings",
              panelCount % series == 0 ? "\(strings) string\(strings == 1 ? "" : "s") of \(series)." : "\(panelCount) panels do not divide into strings of \(series). Parallel strings must have the same length.")
        check("pvAmps", pvAmps <= controller.maxPVAmps ? .ok : .danger, "Panel current into the controller",
              "\(perController) string\(perController == 1 ? "" : "s") can push \(num(pvAmps)) A into a controller rated \(num(controller.maxPVAmps)) A.", "pvCurrent")
        let chargeLimit = controller.maxChargeAmps * Double(controllers)
        check("chargeAmps", chargeAll <= chargeLimit * 1.001 ? .ok : .warning, "Controller charge current",
              "The array can charge at \(num(chargeAll, 0)) A and the controllers pass \(num(chargeLimit, 0)) A." + (chargeAll > chargeLimit * 1.001 ? " Energy above that is lost." : ""))
        check("battery", bank.series > 0 && autonomy >= autonomyDays - 0.005 ? .ok : .warning, "Battery size",
              bank.series == 0 ? "A \(battery.volts) V battery cannot build a \(systemVolts) V bank." : "\(num(bank.totalWh / 1000)) kWh lasts \(num(autonomy)) days; you asked for \(num(autonomyDays)).")
        check("parallel", batteryStrings <= 4 ? .ok : .warning, "Parallel batteries", batteryStrings <= 4 ? "\(batteryStrings) in parallel." : "\(batteryStrings) in parallel share current unevenly. Use larger batteries or a higher voltage.")
        if designSun < 0.05 {
            check("array", .warning, "Array size", "The sun does not rise high enough here in the darkest month, so no array can carry the load then. Plan a generator, wind or a shut-down, or size for the yearly average.")
        } else { check("array", arrayWatts >= needWatts - 0.5 ? .ok : .warning, "Array size",
              "\(num(arrayWatts / 1000, 2)) kWp fitted, \(num(needWatts / 1000, 2)) kWp needed at \(num(designSun)) sun hours\(darkestMonth ? " in the darkest month" : ", the yearly average").") }
        check("inverter", inverter.watts >= load.acWatts * 1.25 - 0.5 ? .ok : .warning, "Inverter power",
              "\(num(inverter.watts, 0)) W for \(num(load.acWatts, 0)) W of appliances plus 25%.")
        check("surge", inverter.surgeWatts >= load.surgeWatts ? .ok : .warning, "Starting surge", "\(num(inverter.surgeWatts, 0)) W available, \(num(load.surgeWatts, 0)) W needed.")
        for (id, name, c, limit) in [("pvCable", "Panel cable", pvCable, 3.0), ("controllerCable", "Controller to battery cable", ctrlCable, 2), ("inverterCable", "Battery to inverter cable", invCable, 2), ("acCable", "AC cable", acCable, 3)] {
            check(id, c.fits ? .ok : .danger, name, c.fits ? "\(c.label), \(num(c.fuse, 0)) A fuse or breaker, \(num(c.dropPercent)) % voltage drop." : "No standard cable carries \(num(c.amps, 0)) A within \(num(limit, 0)) % voltage drop. Shorten the run or raise the voltage.", "cable")
        }
        if chemistry == .lifepo4 && site.minTemp < 0 {
            check("coldBattery", .warning, "Charging in frost", "It gets down to \(num(site.minTemp)) °C here. LiFePO4 cells are damaged by charging below 0 °C: keep them indoors or use a battery with a heater and low-temperature cut-off.")
        }

        let r = Rules.shared
        let findings: [Finding] = r.parts.compactMap { part in
            let p = Protection(rawValue: part.id)!, on = fitted.contains(p)
            var needed = true
            if p == .stringFuses { needed = perController >= 3 }
            if p == .bms { needed = chemistry == .lifepo4 }
            if p == .precharge { needed = systemVolts >= 24 && inverter.watts >= 1000 }
            guard needed || on else { return nil }
            let ok = on || !needed
            var detail = ok ? "Fitted." : part.missing
            if ok && !needed { detail = "Fitted, though this design does not need it." }
            return Finding(id: part.id, level: ok ? .ok : (part.level == "danger" ? .danger : .warning), title: part.name, detail: detail, reference: ref(part.topic))
        }
        return Report(load: load, bank: bank, requiredBatteryWh: BatterySizing.requiredWh(dailyWh: load.batteryWh, days: autonomyDays, chemistry: chemistry),
            requiredStrings: BatterySizing.requiredParallel(dailyWh: load.batteryWh, days: autonomyDays, chemistry: chemistry, unit: battery, system: systemVolts),
            autonomyDays: autonomy, sunHours: sun, designSunHours: designSun, arrayWatts: arrayWatts, requiredArrayWatts: needWatts,
            requiredPanels: panel.watts > 0 ? Int((needWatts / panel.watts - 1e-9).rounded(.up)) : 0, productionWh: production, designProductionWh: arrayWatts * designSun * yield,
            strings: strings, stringsPerController: perController, coldVoc: cold, necTableVoc: panel.voc * PVSizing.necTableFactor(minTemp: site.minTemp) * Double(series), hotVmp: hot,
            maxSeries: maxS, minSeries: minS, pvMaxAmps: pvAmps, chargeAmps: chargeEach, inverterAmps: invAmps, acVolts: acVolts, acAmps: acAmps,
            requiredInverterWatts: load.acWatts * 1.25, surgeMargin: load.surgeWatts > 0 ? inverter.surgeWatts / load.surgeWatts : 0,
            stringFuse: Cables.nextFuse(panel.isc * 1.25 * 1.25, wires), pvCable: pvCable, controllerCable: ctrlCable, inverterCable: invCable, acCable: acCable,
            precharge: pre, sizing: s, protection: findings)
    }

    /// Hour-by-hour power on an average day of `month` (0 is January), after the battery has settled into a daily rhythm.
    public func simulateDay(month: Int) -> [FlowState] {
        let load = LoadSummary(loads, inverterEfficiency: inverter.efficiency), climate = Climate.at(latitude: site.latitude, longitude: site.longitude)
        let half = Sun.halfHours(horizontal: climate.horizontal[month], latitude: site.latitude, day: Sun.meanDay[month], tilt: site.tilt, azimuth: site.azimuth)
        let array = Double(panelCount) * panel.watts * systemEfficiency
        let capacity = BatteryBank(unit: battery, parallel: batteryStrings, system: systemVolts, chemistry: chemistry).totalWh, floor = capacity * (1 - chemistry.depthOfDischarge)
        // Share of the daily energy used in each hour: quiet nights, a morning rise and an evening peak.
        let shape: [Double] = [2, 2, 2, 2, 2, 3, 4, 5, 5, 4, 4, 4, 5, 4, 4, 4, 4, 5, 7, 8, 7, 6, 4, 3], sum = shape.reduce(0, +)
        var stored = capacity, day: [FlowState] = []
        for _ in 0..<7 {
            day = []
            for h in 0..<24 {
                let sunWh = array * (half[2 * h] + half[2 * h + 1]), use = load.batteryWh * shape[h] / sum
                let net = sunWh - use
                var battery = net
                if net >= 0 { battery = min(net, max(0, capacity - stored) / chemistry.roundTripEfficiency); stored += battery * chemistry.roundTripEfficiency }
                else { battery = -min(-net, max(0, stored - floor)); stored += battery }
                let used = net >= 0 ? use : sunWh - battery
                day.append(FlowState(hour: h, pvWatts: used + battery, availableWatts: sunWh, loadWatts: used, batteryWatts: battery, soc: capacity > 0 ? stored / capacity : 0, shortWatts: max(0, use - used)))
            }
        }
        return day
    }
}

/// Average power during one hour. `batteryWatts` is positive while charging.
public struct FlowState: Codable, Hashable, Sendable, Identifiable {
    public var hour: Int
    public var pvWatts: Double
    /// What the panels could give; more than `pvWatts` when the battery is full.
    public var availableWatts: Double
    public var loadWatts: Double
    public var batteryWatts: Double
    public var soc: Double
    /// Demand that could not be met because the battery reached its lower limit.
    public var shortWatts: Double
    public var id: Int { hour }
}

/// A number as typed, with either a point or a comma before the decimals, whatever the device's region. Nil when it is not a number.
public func typedNumber(_ text: String) -> Double? {
    var t = text.filter { !$0.isWhitespace }.replacingOccurrences(of: "\u{2212}", with: "-").replacingOccurrences(of: ",", with: ".")
    // With several marks, as in 1,234.5, only the last one starts the decimals.
    if let last = t.lastIndex(of: ".") { t = t[..<last].replacingOccurrences(of: ".", with: "") + t[last...] }
    guard let v = Double(t), v.isFinite, !t.lowercased().contains(where: { $0.isLetter }) else { return nil }
    return v
}
