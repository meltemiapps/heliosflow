// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

enum Bundled {
    static func data(_ name: String, _ ext: String) -> Data {
        guard let u = Bundle.module.url(forResource: name, withExtension: ext), let d = try? Data(contentsOf: u) else { fatalError("Missing resource \(name).\(ext)") }
        return d
    }
    static func json<T: Decodable>(_ name: String, as: T.Type = T.self) -> T {
        do { return try JSONDecoder().decode(T.self, from: data(name, "json")) } catch { fatalError("\(name).json: \(error)") }
    }
    static let climate = data("climate", "bin")
    static let countries = data("countries", "bin")
}

/// Average sunshine and extreme temperatures from the bundled NASA POWER climatology (2001 to 2025, 1 degree cells).
public struct Climate: Codable, Hashable, Sendable {
    /// kWh/m² a day on level ground, January to December. The same number is the peak sun hours of a flat panel.
    public var horizontal: [Double]
    /// Coldest and hottest hour of the 25 years in the area.
    public var minTemp: Double
    public var maxTemp: Double

    public static func at(latitude: Double, longitude: Double) -> Climate {
        let y = min(179, max(0, Int((latitude + 90).rounded(.down)))), x = ((Int((longitude + 180).rounded(.down)) % 360) + 360) % 360
        let d = Bundled.climate, o = (y * 360 + x) * 14
        return Climate(horizontal: (0..<12).map { Double(d[o + $0]) / 20 }, minTemp: Double(Int8(bitPattern: d[o + 12])), maxTemp: Double(Int8(bitPattern: d[o + 13])))
    }
}

/// Mains supply and wiring rules of a country.
public struct Region: Codable, Hashable, Sendable, Identifiable {
    public enum Family: String, Codable, Sendable { case bs7671 = "BS7671", nec = "NEC", asnzs = "ASNZS", jis = "JIS", iec = "IEC" }
    public var iso: String
    public var name: String
    public var volts: Int
    /// Second household voltage, such as 240 V between the two lines in North America.
    public var highVolts: Int?
    public var hz: [Int]
    public var plugs: String
    public var family: Family
    public var standard: String
    public var id: String { iso }

    public var wireSystem: WireSystem { family == .nec ? .awg : .metric }
    public var supply: String {
        (highVolts.map { "\(volts)/\($0) V" } ?? "\(volts) V") + ", " + hz.map(String.init).joined(separator: " or ") + " Hz"
    }

    public static let all: [Region] = Bundled.json("regions")
    public static let other = all.last!
    public static func named(_ iso: String) -> Region { all.first { $0.iso == iso } ?? other }

    /// Country at a point from a 0.25 degree map, looking up to about 80 km around when the point is at sea. Can be wrong near borders.
    public static func at(latitude: Double, longitude: Double) -> Region? {
        let cy = min(719, max(0, Int(((90 - latitude) * 4).rounded(.down)))), cx = Int(((longitude + 180) * 4).rounded(.down)), d = Bundled.countries
        for r in 0...3 {
            var best: (Int, Int)?
            for dy in -r...r { for dx in -r...r where max(abs(dy), abs(dx)) == r {
                let y = cy + dy, x = ((cx + dx) % 1440 + 1440) % 1440
                guard (0..<720).contains(y), d[y * 1440 + x] != 0 else { continue }
                if best == nil || dy * dy + dx * dx < best!.0 { best = (dy * dy + dx * dx, Int(d[y * 1440 + x])) }
            } }
            if let best { return all[best.1 - 1] }
        }
        return nil
    }
    /// Japan has 50 Hz in the east and 60 Hz in the west; the border runs near 138° E.
    public func frequency(longitude: Double) -> Int { iso == "JP" ? (longitude >= 138 ? 50 : 60) : hz[0] }
}
