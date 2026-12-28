// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

public struct Panel: Codable, Hashable, Sendable {
    public var watts: Double
    public var voc: Double
    public var vmp: Double
    public var isc: Double
    public var imp: Double
    /// Temperature coefficients in percent per degree Celsius, both negative, from the data sheet.
    public var vocCoefficient: Double
    public var powerCoefficient: Double
    public init(watts: Double, voc: Double, vmp: Double, isc: Double, imp: Double, vocCoefficient: Double = -0.27, powerCoefficient: Double = -0.35) {
        self.watts = watts; self.voc = voc; self.vmp = vmp; self.isc = isc; self.imp = imp
        self.vocCoefficient = vocCoefficient; self.powerCoefficient = powerCoefficient
    }
}

public enum PVSizing {
    /// Open-circuit voltage at a cold cell temperature, by the data sheet coefficient (NEC 690.7(A)(1), IEC 60364-7-712).
    public static func coldVoc(_ panel: Panel, minTemp: Double) -> Double {
        panel.voc * (1 + panel.vocCoefficient / 100 * (min(25, minTemp) - 25))
    }
    /// Correction factor for crystalline silicon from NEC Table 690.7(A), used when the coefficient is not known.
    public static func necTableFactor(minTemp: Double) -> Double {
        let table: [(Double, Double)] = [(25, 1.00), (20, 1.02), (15, 1.04), (10, 1.06), (5, 1.08), (0, 1.10), (-5, 1.12), (-10, 1.14), (-15, 1.16),
                                         (-20, 1.18), (-25, 1.20), (-30, 1.21), (-35, 1.23), (-40, 1.25)]
        return table.first { minTemp >= $0.0 }?.1 ?? 1.25
    }
    /// Working voltage on a hot roof, with cells 35 degrees above the hottest air.
    public static func hotVmp(_ panel: Panel, maxTemp: Double) -> Double {
        panel.vmp * (1 + panel.powerCoefficient / 100 * (max(25, maxTemp + 35) - 25))
    }
    /// Most panels in one string that stay below the controller's voltage limit on the coldest morning.
    public static func maxSeries(_ panel: Panel, minTemp: Double, controllerVolts: Double) -> Int {
        let v = coldVoc(panel, minTemp: minTemp)
        return v > 0 ? max(0, Int((controllerVolts / v + 1e-9).rounded(.down))) : 0
    }
    /// Fewest panels in one string that still charge the battery on the hottest day. MPPT controllers need about 5 V above the battery.
    public static func minSeries(_ panel: Panel, maxTemp: Double, chargeVolts: Double) -> Int {
        let v = hotVmp(panel, maxTemp: maxTemp)
        return v > 0 ? max(1, Int(((chargeVolts + 5) / v - 1e-9).rounded(.up))) : 0
    }
    /// Highest current the array can push: short-circuit current plus 25% for bright cloud edges (NEC 690.8(A)).
    public static func maxCurrent(_ panel: Panel, parallel: Int) -> Double { panel.isc * Double(parallel) * 1.25 }
    /// Array power that covers the daily energy with `sunHours` of full sun.
    public static func requiredWatts(dailyWh: Double, sunHours: Double, systemEfficiency: Double, chemistry: Chemistry) -> Double {
        let yield = sunHours * systemEfficiency * chemistry.roundTripEfficiency
        return yield > 0 ? dailyWh / yield : 0
    }
}

/// Limits a capacitor's charging current when an inverter is first connected.
public struct Precharge: Codable, Hashable, Sendable {
    public var ohms: Double
    public var peakAmps: Double
    public var timeConstant: Double
    /// Five time constants: the capacitors are more than 99% charged.
    public var seconds: Double
    /// Energy the resistor absorbs once, equal to the energy left in the capacitors.
    public var joules: Double
    public var peakWatts: Double
    /// Rating for a wire-wound resistor: twice the average power during the charge.
    public var resistorWatts: Double
    /// Surge without a resistor, through `cableOhms` of wiring and battery resistance.
    public var unprotectedAmps: Double

    static let e12 = [1, 1.2, 1.5, 1.8, 2.2, 2.7, 3.3, 3.9, 4.7, 5.6, 6.8, 8.2]
    static let ratings: [Double] = [5, 10, 25, 50, 100, 200, 300, 500, 1000]

    public static func nextE12(_ ohms: Double) -> Double {
        guard ohms > 0, ohms.isFinite else { return 0 }
        let decade = pow(10, floor(log10(ohms) + 1e-9))
        let step = e12.first { $0 * decade >= ohms * (1 - 1e-9) } ?? 10
        return ((step * decade) * 1000).rounded() / 1000
    }

    public init(volts: Double, microfarads: Double, maxAmps: Double, cableOhms: Double = 0.02) {
        let farads = max(0, microfarads) * 1e-6
        ohms = Self.nextE12(volts / max(0.1, maxAmps))
        peakAmps = ohms > 0 ? volts / ohms : 0
        timeConstant = ohms * farads
        seconds = 5 * timeConstant
        joules = 0.5 * farads * volts * volts
        peakWatts = volts * peakAmps
        let average = seconds > 0 ? joules / seconds : 0
        resistorWatts = Self.ratings.first { $0 >= 2 * average } ?? 2 * average
        unprotectedAmps = cableOhms > 0 ? volts / cableOhms : 0
    }

    /// Voltage across the capacitors after `t` seconds.
    public static func volts(at t: Double, supply: Double, timeConstant: Double) -> Double {
        timeConstant > 0 ? supply * (1 - exp(-t / timeConstant)) : supply
    }
}
