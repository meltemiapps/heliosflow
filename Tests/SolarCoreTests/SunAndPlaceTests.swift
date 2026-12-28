// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import Testing
@testable import SolarCore

@Suite struct SunTests {
    @Test func declinationAtSolstices() { #expect(near(Sun.declination(day: 172), 23.45, 0.01)); #expect(near(Sun.declination(day: 355), -23.45, 0.01)); #expect(near(Sun.declination(day: 81), 0, 0.01)) }
    @Test func noonHeight() {
        #expect(near(Sun.position(latitude: 38, day: 81, solarHour: 12).elevation, 52, 0.01))
        #expect(near(Sun.position(latitude: 38, day: 172, solarHour: 12).elevation, 75.45, 0.01))
    }
    @Test func direction() {
        #expect(near(Sun.position(latitude: 38, day: 81, solarHour: 12).azimuth, 180, 0.1)); #expect(near(Sun.position(latitude: 38, day: 81, solarHour: 6).azimuth, 90, 0.2))
        #expect(near(Sun.position(latitude: 38, day: 81, solarHour: 18).azimuth, 270, 0.2))
        let south = Sun.position(latitude: -34, day: 172, solarHour: 12).azimuth; #expect(min(south, 360 - south) < 0.1)
    }
    @Test func dayLengths() { #expect(near(Sun.dayLength(latitude: 0, day: 172), 12, 0.01)); #expect(Sun.dayLength(latitude: 75, day: 172) == 24); #expect(Sun.dayLength(latitude: 75, day: 355) == 0); #expect(near(Sun.dayLength(latitude: 51.5, day: 172), 16.4, 0.15)) }
    @Test func equationOfTime() { #expect(near(Sun.equationOfTime(day: 307), 16.4, 0.3)); #expect(near(Sun.equationOfTime(day: 42), -14.2, 0.3)) }

    @Test func flatPanelGetsTheHorizontalEnergy() { for lat in [-34.0, 0, 38, 60] { #expect(near(Sun.halfHours(horizontal: 4, latitude: lat, day: 105, tilt: 0, azimuth: 180).reduce(0, +), 4, 1e-9)) } }
    @Test func polarNightGivesNothing() { #expect(Sun.halfHours(horizontal: 0, latitude: 80, day: 344, tilt: 45, azimuth: 180).reduce(0, +) == 0) }
    @Test func hemispheresMirrorEachOther() {
        // Same distance from the equator, opposite season and direction. The Earth-Sun distance differs slightly between the seasons.
        let n = Sun.halfHours(horizontal: 5, latitude: 35, day: 80, tilt: 35, azimuth: 180).reduce(0, +), s = Sun.halfHours(horizontal: 5, latitude: -35, day: 81, tilt: 35, azimuth: 0).reduce(0, +)
        #expect(near(n, s, 0.05)); #expect(Sun.bestAzimuth(latitude: 35) == 180 && Sun.bestAzimuth(latitude: -35) == 0)
    }
    @Test func bestTiltsAreSensible() { // PVGIS gives 32 to 34° for Athens; Jacobson and Jadhav (2018) give 29°
        let a = Sun.bestTilts(horizontal: Climate.at(latitude: 37.98, longitude: 23.73).horizontal, latitude: 37.98)
        #expect((26...36).contains(a.year)); #expect(a.summer < a.year && a.year < a.winter && a.darkest >= a.winter)
        let s = Sun.bestTilts(horizontal: Climate.at(latitude: -33.87, longitude: 151.2).horizontal, latitude: -33.87); #expect((24...38).contains(s.year))
    }
    @Test func tiltedAthensYearIsPlausible() { // PVGIS: about 5.2 to 5.6 kWh/m² a day on the best fixed plane
        let m = Sun.monthly(horizontal: Climate.at(latitude: 37.98, longitude: 23.73).horizontal, latitude: 37.98, tilt: 31, azimuth: 180)
        #expect((5.0...5.9).contains(Sun.yearlyMean(m)))
    }
}

@Suite struct PlaceTests {
    @Test func climateMatchesNASA() { // power.larc.nasa.gov, 37.9 N 23.7 E: January 2.21, July 7.76, coldest hour -2.2 °C at the point
        let c = Climate.at(latitude: 37.9, longitude: 23.7)
        #expect(near(c.horizontal[0], 2.21, 0.03) && near(c.horizontal[6], 7.76, 0.03)); #expect(c.minTemp <= -2.2 && c.maxTemp >= 42.5)
    }
    @Test func edgesOfTheMap() { for (a, b) in [(90.0, 180.0), (-90, -180), (0, 180), (0, -180), (89.99, 179.99)] { #expect(Climate.at(latitude: a, longitude: b).horizontal.count == 12); _ = Region.at(latitude: a, longitude: b) } }
    @Test(arguments: [("GB", 51.5, -0.12, "230 V, 50 Hz", "BS7671"), ("GR", 37.98, 23.73, "230 V, 50 Hz", "IEC"), ("US", 37.77, -122.41, "120/240 V, 60 Hz", "NEC"), ("JP", 35.68, 139.69, "100/200 V, 50 or 60 Hz", "JIS"),
                      ("AU", -33.86, 151.2, "230 V, 50 Hz", "ASNZS"), ("CA", 45.4, -75.7, "120/240 V, 60 Hz", "NEC"), ("IE", 53.35, -6.26, "230 V, 50 Hz", "IEC"), ("CY", 34.9, 33.6, "230 V, 50 Hz", "IEC")])
    func countries(iso: String, lat: Double, lon: Double, supply: String, family: String) {
        let r = Region.at(latitude: lat, longitude: lon); #expect(r?.iso == iso && r?.supply == supply && r?.family.rawValue == family)
    }
    @Test func japanSplitsIntoTwoFrequencies() { let j = Region.named("JP"); #expect(j.frequency(longitude: 139.7) == 50 && j.frequency(longitude: 135.5) == 60) }
    @Test func openSeaHasNoCountry() { #expect(Region.at(latitude: 30, longitude: -40) == nil) }
    @Test func everyRegionIsUsable() {
        #expect(Region.all.count > 200); #expect(Set(Region.all.map(\.iso)).count == Region.all.count)
        for r in Region.all { #expect((100...240).contains(r.volts) && r.hz.allSatisfy { $0 == 50 || $0 == 60 } && !r.standard.isEmpty) }
    }
}
