// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

public enum Sun {
    static let rad = Double.pi / 180
    /// Average day of each month (Klein 1977).
    public static let meanDay = [17, 47, 75, 105, 135, 162, 198, 228, 258, 288, 318, 344]
    public static let monthDays = [31.0, 28.25, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]

    /// Degrees (Cooper).
    public static func declination(day: Int) -> Double { 23.45 * sin(rad * 360 * Double(284 + day) / 365) }

    /// Half the day length as an angle, 0 in polar night and 180 in polar day.
    public static func sunsetAngle(latitude: Double, day: Int) -> Double {
        let x = -tan(rad * min(89.9, max(-89.9, latitude))) * tan(rad * declination(day: day))
        return acos(min(1, max(-1, x))) / rad
    }
    public static func dayLength(latitude: Double, day: Int) -> Double { sunsetAngle(latitude: latitude, day: day) * 2 / 15 }

    /// Sun height and compass direction. `solarHour` is 12 when the sun crosses the meridian.
    public static func position(latitude: Double, day: Int, solarHour: Double) -> (elevation: Double, azimuth: Double) {
        let phi = rad * latitude, d = rad * declination(day: day), w = rad * 15 * (solarHour - 12)
        let sinH = sin(phi) * sin(d) + cos(phi) * cos(d) * cos(w)
        let az = atan2(-cos(d) * sin(w), cos(phi) * sin(d) - sin(phi) * cos(d) * cos(w)) / rad
        return (asin(min(1, max(-1, sinH))) / rad, (az + 360).truncatingRemainder(dividingBy: 360))
    }
    /// Minutes that solar time runs ahead of mean time (Spencer).
    public static func equationOfTime(day: Int) -> Double {
        let b = 2 * Double.pi * Double(day - 1) / 365
        return 229.18 * (0.000075 + 0.001868 * cos(b) - 0.032077 * sin(b) - 0.014615 * cos(2 * b) - 0.04089 * sin(2 * b))
    }
    public static func solarHour(clockHour: Double, utcOffset: Double, longitude: Double, day: Int) -> Double {
        clockHour + (longitude / 15 - utcOffset) + equationOfTime(day: day) / 60
    }

    /// Direction fixed panels face for the most energy: the equator. True, not magnetic, degrees.
    public static func bestAzimuth(latitude: Double) -> Double { latitude >= 0 ? 180 : 0 }

    /// Energy on a tilted panel for each half hour of an average day, in kWh/m², from the daily total on level ground.
    /// Day shape: Collares-Pereira and Rabl. Diffuse share: Erbs monthly correlation. Sky: isotropic (Liu and Jordan), ground reflectance 0.2.
    public static func halfHours(horizontal h: Double, latitude: Double, day: Int, tilt: Double, azimuth: Double) -> [Double] {
        var out = [Double](repeating: 0, count: 48)
        let ws = sunsetAngle(latitude: latitude, day: day), w = rad * ws
        let phi = rad * latitude, d = rad * declination(day: day)
        let h0 = 24 / .pi * 1.367 * (1 + 0.033 * cos(rad * 360 * Double(day) / 365)) * (cos(phi) * cos(d) * sin(w) + w * sin(phi) * sin(d))
        guard h > 0, ws > 1, h0 > 0.05 else { return out }
        let kt = min(0.8, max(0.3, h / h0)), k2 = kt * kt, k3 = k2 * kt
        let diffuseShare = min(1, max(0, ws <= 81.4 ? 1.391 - 3.560 * kt + 4.189 * k2 - 2.137 * k3 : 1.311 - 3.022 * kt + 3.427 * k2 - 1.821 * k3))
        let a = 0.409 + 0.5016 * sin(w - rad * 60), b = 0.6609 - 0.4767 * sin(w - rad * 60)
        var total = [Double](repeating: 0, count: 48), diffuse = total
        for i in 0..<48 {
            let x = rad * 15 * ((Double(i) + 0.5) / 2 - 12)
            guard abs(x) < w else { continue }
            diffuse[i] = cos(x) - cos(w)
            total[i] = max(0, (a + b * cos(x)) * diffuse[i])
        }
        let st = total.reduce(0, +), sd = diffuse.reduce(0, +)
        guard st > 0, sd > 0 else { return out }
        let beta = rad * tilt
        for i in 0..<48 where total[i] > 0 {
            let global = h * total[i] / st, scattered = min(global, h * diffuseShare * diffuse[i] / sd), beam = global - scattered
            let p = position(latitude: latitude, day: day, solarHour: (Double(i) + 0.5) / 2)
            let sinH = sin(rad * p.elevation)
            let incidence = sinH * cos(beta) + cos(rad * p.elevation) * sin(beta) * cos(rad * (p.azimuth - azimuth))
            // Below 5 degrees the ratio of tilted to level light runs away, so that light counts as it would on level ground.
            let direct = sinH > 0.087 ? beam * max(0, incidence) / sinH : beam
            out[i] = direct + scattered * (1 + cos(beta)) / 2 + global * 0.2 * (1 - cos(beta)) / 2
        }
        return out
    }

    /// Peak sun hours a day for each month on a tilted panel.
    public static func monthly(horizontal: [Double], latitude: Double, tilt: Double, azimuth: Double) -> [Double] {
        (0..<12).map { halfHours(horizontal: horizontal[$0], latitude: latitude, day: meanDay[$0], tilt: tilt, azimuth: azimuth).reduce(0, +) }
    }
    public static func yearlyMean(_ monthly: [Double]) -> Double { zip(monthly, monthDays).reduce(0) { $0 + $1.0 * $1.1 } / monthDays.reduce(0, +) }

    public struct Tilts: Codable, Hashable, Sendable {
        /// Most energy over the year.
        public var year: Double
        /// Most energy in the darkest month, which sets the size of an off-grid system.
        public var darkest: Double
        /// Best tilt for the half year with high sun and with low sun, for frames you adjust twice a year.
        public var summer: Double
        public var winter: Double
    }
    /// Tries every whole degree from flat to vertical, facing the equator.
    public static func bestTilts(horizontal: [Double], latitude: Double) -> Tilts {
        let az = bestAzimuth(latitude: latitude), north = latitude >= 0
        let warm = Set(north ? [3, 4, 5, 6, 7, 8] : [9, 10, 11, 0, 1, 2])
        var best = Tilts(year: 0, darkest: 0, summer: 0, winter: 0), y = -1.0, m = -1.0, s = -1.0, w = -1.0
        for t in 0...90 {
            let p = monthly(horizontal: horizontal, latitude: latitude, tilt: Double(t), azimuth: az), e = zip(p, monthDays).map { $0 * $1 }
            let total = e.reduce(0, +), low = p.min()!, hot = warm.reduce(0.0) { $0 + e[$1] }, cold = total - hot
            if total > y + 1e-9 { y = total; best.year = Double(t) }
            if low > m + 1e-9 { m = low; best.darkest = Double(t) }
            if hot > s + 1e-9 { s = hot; best.summer = Double(t) }
            if cold > w + 1e-9 { w = cold; best.winter = Double(t) }
        }
        if m < 0.05 { best.darkest = best.winter } // polar night: no tilt helps in the darkest month
        return best
    }
}
