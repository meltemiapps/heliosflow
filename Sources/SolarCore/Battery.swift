// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

public enum Chemistry: String, Codable, CaseIterable, Sendable, Identifiable {
    case lifepo4, agm, flooded
    public var id: String { rawValue }
    public var name: String {
        switch self { case .lifepo4: "LiFePO4"; case .agm: "AGM / Gel"; case .flooded: "Flooded lead-acid" }
    }
    /// Share of the rated capacity used in normal service.
    public var depthOfDischarge: Double { self == .lifepo4 ? 0.8 : 0.5 }
    /// Energy out divided by energy in.
    public var roundTripEfficiency: Double { switch self { case .lifepo4: 0.95; case .agm: 0.85; case .flooded: 0.80 } }
    /// Volts of a "12 V class" block: resting nominal, charging, and near empty.
    var nominalPer12: Double { self == .lifepo4 ? 12.8 : 12 }
    var chargePer12: Double { self == .lifepo4 ? 14.2 : 14.4 }
    var lowPer12: Double { self == .lifepo4 ? 12 : 11 }

    public func nominalVolts(_ system: Int) -> Double { nominalPer12 * Double(system) / 12 }
    public func chargeVolts(_ system: Int) -> Double { chargePer12 * Double(system) / 12 }
    public func lowVolts(_ system: Int) -> Double { lowPer12 * Double(system) / 12 }
}

/// One battery as you buy it.
public struct BatteryUnit: Codable, Hashable, Sendable {
    /// Voltage class on the label: 2, 6, 12, 24 or 48. A 51.2 V LiFePO4 battery is class 48.
    public var volts: Int
    public var ampHours: Double
    public init(volts: Int, ampHours: Double) { self.volts = volts; self.ampHours = ampHours }
}

public struct BatteryBank: Codable, Hashable, Sendable {
    public var series: Int
    public var parallel: Int
    public var ampHours: Double
    public var nominalVolts: Double
    public var totalWh: Double
    public var usableWh: Double
    public var units: Int { series * parallel }

    public init(unit: BatteryUnit, parallel: Int, system: Int, chemistry: Chemistry) {
        series = BatterySizing.series(unit: unit, system: system)
        self.parallel = max(0, parallel)
        ampHours = Double(self.parallel) * max(0, unit.ampHours)
        nominalVolts = chemistry.nominalVolts(system)
        totalWh = ampHours * nominalVolts
        usableWh = totalWh * chemistry.depthOfDischarge
    }
}

public enum BatterySizing {
    public static let systemVoltages = [12, 24, 48]

    /// Batteries in each series string. A unit whose voltage does not divide the system voltage gives 0.
    public static func series(unit: BatteryUnit, system: Int) -> Int {
        unit.volts > 0 && system % unit.volts == 0 ? system / unit.volts : 0
    }
    /// Rated capacity that leaves `dailyWh` for `days` within the depth of discharge.
    public static func requiredWh(dailyWh: Double, days: Double, chemistry: Chemistry) -> Double {
        dailyWh * max(0, days) / chemistry.depthOfDischarge
    }
    public static func requiredParallel(dailyWh: Double, days: Double, chemistry: Chemistry, unit: BatteryUnit, system: Int) -> Int {
        guard unit.ampHours > 0, series(unit: unit, system: system) > 0 else { return 0 }
        let ampHours = requiredWh(dailyWh: dailyWh, days: days, chemistry: chemistry) / chemistry.nominalVolts(system)
        return max(1, Int((ampHours / unit.ampHours - 1e-9).rounded(.up)))
    }
    /// Keeps the battery current of the load near or below 100 to 125 A.
    public static func suggestedSystemVoltage(peakWatts: Double, dailyWh: Double) -> Int {
        if peakWatts > 2400 || dailyWh > 6000 { return 48 }
        return peakWatts > 1200 || dailyWh > 2000 ? 24 : 12
    }
}
