// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

public enum WireSystem: String, Codable, CaseIterable, Sendable, Identifiable {
    case awg, metric
    public var id: String { rawValue }
    public var name: String { self == .awg ? "AWG" : "mm²" }
}

public struct WireSize: Codable, Hashable, Sendable {
    public var label: String
    public var area: Double
    /// Amps in air at 30 °C, before correction.
    public var ampacity: Double
}

public struct CableResult: Codable, Hashable, Sendable {
    public var label: String
    public var runs: Int
    public var area: Double
    /// Current the cable can carry at the given temperature, all runs together.
    public var ampacity: Double
    public var amps: Double
    public var fuse: Double
    public var dropVolts: Double
    public var dropPercent: Double
    /// False when even four of the largest cables are not enough.
    public var fits: Bool
}

public enum Cables {
    /// Copper, 75 °C column of NEC Table 310.16. Sizes 14 to 10 are held to the NEC 240.4(D) limits.
    public static let awg: [WireSize] = [("14", 2.08, 15), ("12", 3.31, 20), ("10", 5.26, 30), ("8", 8.37, 50), ("6", 13.3, 65), ("4", 21.2, 85), ("3", 26.7, 100),
        ("2", 33.6, 115), ("1", 42.4, 130), ("1/0", 53.5, 150), ("2/0", 67.4, 175), ("3/0", 85.0, 200), ("4/0", 107.2, 230)]
        .map { WireSize(label: $0.0 + " AWG", area: $0.1, ampacity: $0.2) }
    /// Copper, 70 °C PVC single-core, clipped direct, two cables (BS 7671 Table 4D1A, reference method C).
    public static let metric: [WireSize] = [("1.5", 1.5, 20), ("2.5", 2.5, 27), ("4", 4, 37), ("6", 6, 47), ("10", 10, 65), ("16", 16, 87), ("25", 25, 114),
        ("35", 35, 141), ("50", 50, 182), ("70", 70, 234), ("95", 95, 284), ("120", 120, 330)]
        .map { WireSize(label: $0.0 + " mm²", area: $0.1, ampacity: $0.2) }
    /// NEC 240.6(A) and IEC 60269 / 60898 standard ratings.
    public static let necFuses: [Double] = [5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 60, 70, 80, 90, 100, 110, 125, 150, 175, 200, 225, 250, 300, 350, 400, 450, 500, 600]
    public static let iecFuses: [Double] = [6, 10, 16, 20, 25, 32, 40, 50, 63, 80, 100, 125, 160, 200, 250, 315, 400, 500, 630]

    public static func sizes(_ s: WireSystem) -> [WireSize] { s == .awg ? awg : metric }
    public static func fuses(_ s: WireSystem) -> [Double] { s == .awg ? necFuses : iecFuses }

    /// Smallest standard fuse or breaker at or above `amps`.
    public static func nextFuse(_ amps: Double, _ s: WireSystem) -> Double {
        fuses(s).first { $0 >= amps - 1e-9 } ?? (amps / 100).rounded(.up) * 100
    }
    /// Ohm·mm²/m of copper at a conductor temperature.
    public static func resistivity(at celsius: Double) -> Double { 0.017241 * (1 + 0.00393 * (celsius - 20)) }
    /// Current reduction for air above 30 °C. No credit is taken for cooler air.
    public static func temperatureFactor(ambient: Double, _ s: WireSystem) -> Double {
        let limit = s == .awg ? 75.0 : 70.0
        return ambient <= 30 ? 1 : max(0, (limit - ambient) / (limit - 30)).squareRoot()
    }
    /// Volts lost along both conductors of a two-wire circuit with hot copper.
    public static func voltageDrop(amps: Double, oneWayMetres: Double, area: Double) -> Double {
        area > 0 ? 2 * max(0, oneWayMetres) * amps * resistivity(at: 70) / area : 0
    }

    /// Picks a fuse of at least `margin` × `amps`, then the smallest cable that the fuse protects and that keeps the voltage drop within the limit.
    /// `dropAmps` is the working current when it differs from the design current.
    public static func size(amps: Double, dropAmps: Double? = nil, margin: Double = 1.25, volts: Double, oneWayMetres: Double, dropLimitPercent: Double,
                            ambient: Double, system: WireSystem) -> CableResult {
        let fuse = nextFuse(amps * margin, system), factor = temperatureFactor(ambient: ambient, system), working = dropAmps ?? amps
        func result(_ w: WireSize, _ runs: Int, _ fits: Bool) -> CableResult {
            let drop = voltageDrop(amps: working, oneWayMetres: oneWayMetres, area: w.area * Double(runs))
            return CableResult(label: runs > 1 ? "\(runs) × \(w.label)" : w.label, runs: runs, area: w.area, ampacity: w.ampacity * factor * Double(runs), amps: amps, fuse: fuse,
                               dropVolts: drop, dropPercent: volts > 0 ? drop / volts * 100 : 0, fits: fits)
        }
        for runs in 1...4 {
            // Parallel conductors are only allowed from 1/0 AWG (NEC 310.10(G)); the same floor, 50 mm², is used for metric.
            for w in sizes(system) where runs == 1 || w.area >= 50 {
                let r = result(w, runs, true)
                if r.ampacity >= fuse - 1e-9 && r.dropPercent <= dropLimitPercent + 1e-9 { return r }
            }
        }
        return result(sizes(system).last!, 4, false)
    }
}
