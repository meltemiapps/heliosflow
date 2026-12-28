// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

/// One appliance, or several of the same kind.
public struct Load: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var watts: Double
    public var quantity: Int
    public var hoursPerDay: Double
    /// Starting power divided by running power. Motors and compressors are 3 to 7, electronics 1.
    public var surge: Double
    /// Runs straight from the battery, without the inverter.
    public var isDC: Bool

    public init(id: UUID = UUID(), name: String, watts: Double, quantity: Int = 1, hoursPerDay: Double, surge: Double = 1, isDC: Bool = false) {
        self.id = id; self.name = name; self.watts = watts; self.quantity = quantity
        self.hoursPerDay = hoursPerDay; self.surge = surge; self.isDC = isDC
    }

    public var runningWatts: Double { max(0, watts) * Double(max(0, quantity)) }
    public var dailyWh: Double { runningWatts * min(24, max(0, hoursPerDay)) }
}

public struct LoadSummary: Codable, Hashable, Sendable {
    public var acWh: Double
    public var dcWh: Double
    /// Energy taken from the battery in a day: AC energy divided by inverter efficiency, plus DC energy.
    public var batteryWh: Double
    /// Every AC appliance running at once.
    public var acWatts: Double
    public var dcWatts: Double
    /// Every AC appliance running while the one with the largest starting jump starts.
    public var surgeWatts: Double

    public init(_ loads: [Load], inverterEfficiency: Double) {
        let ac = loads.filter { !$0.isDC && $0.quantity > 0 }, dc = loads.filter { $0.isDC && $0.quantity > 0 }
        acWh = ac.reduce(0) { $0 + $1.dailyWh }
        dcWh = dc.reduce(0) { $0 + $1.dailyWh }
        batteryWh = acWh / min(1, max(0.5, inverterEfficiency)) + dcWh
        acWatts = ac.reduce(0) { $0 + $1.runningWatts }
        dcWatts = dc.reduce(0) { $0 + $1.runningWatts }
        surgeWatts = acWatts + (ac.map { max(0, $0.watts) * max(0, $0.surge - 1) }.max() ?? 0)
    }
}
