// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import Testing
@testable import SolarCore

func near(_ a: Double, _ b: Double, _ tolerance: Double = 1e-6) -> Bool { abs(a - b) <= tolerance }

@Suite struct LoadTests {
    let loads = [Load(name: "Fridge", watts: 100, hoursPerDay: 10, surge: 5), Load(name: "Pump", watts: 750, hoursPerDay: 1, surge: 3),
                 Load(name: "Lights", watts: 9, quantity: 10, hoursPerDay: 5), Load(name: "Router", watts: 12, hoursPerDay: 24, isDC: true)]

    @Test func dailyEnergy() {
        let s = LoadSummary(loads, inverterEfficiency: 0.9)
        #expect(near(s.acWh, 1000 + 750 + 450)); #expect(near(s.dcWh, 288))
        #expect(near(s.batteryWh, 2200 / 0.9 + 288))
    }
    @Test func surgeIsEverythingRunningPlusTheLargestJump() {
        let s = LoadSummary(loads, inverterEfficiency: 0.9)
        #expect(near(s.acWatts, 940)); #expect(near(s.surgeWatts, 940 + 750 * 2))
    }
    @Test func badInputCannotGoNegative() {
        let s = LoadSummary([Load(name: "x", watts: -5, quantity: -1, hoursPerDay: 40, surge: 0)], inverterEfficiency: 0)
        #expect(s.batteryWh == 0 && s.surgeWatts == 0)
        #expect(Load(name: "x", watts: 10, hoursPerDay: 40).dailyWh == 240)
    }
}

@Suite struct BatteryTests {
    @Test(arguments: [(Chemistry.lifepo4, 12500.0), (.agm, 20000), (.flooded, 20000)])
    func requiredCapacity(chemistry: Chemistry, wh: Double) { #expect(near(BatterySizing.requiredWh(dailyWh: 5000, days: 2, chemistry: chemistry), wh)) }

    @Test func seriesAndParallel() {
        let agm = BatteryUnit(volts: 12, ampHours: 200)
        #expect(BatterySizing.series(unit: agm, system: 48) == 4)
        // 20 kWh / 48 V = 416.7 Ah -> 3 strings of 200 Ah
        #expect(BatterySizing.requiredParallel(dailyWh: 5000, days: 2, chemistry: .agm, unit: agm, system: 48) == 3)
        let b = BatteryBank(unit: agm, parallel: 3, system: 48, chemistry: .agm)
        #expect(b.units == 12 && near(b.ampHours, 600) && near(b.totalWh, 28800) && near(b.usableWh, 14400))
    }
    @Test func lithiumUsesItsRealVoltage() {
        let b = BatteryBank(unit: BatteryUnit(volts: 48, ampHours: 100), parallel: 1, system: 48, chemistry: .lifepo4)
        #expect(near(b.nominalVolts, 51.2) && near(b.totalWh, 5120))
    }
    @Test func mismatchedVoltageIsRefused() {
        #expect(BatterySizing.series(unit: BatteryUnit(volts: 48, ampHours: 100), system: 24) == 0)
        #expect(BatterySizing.requiredParallel(dailyWh: 1, days: 1, chemistry: .agm, unit: BatteryUnit(volts: 0, ampHours: 1), system: 12) == 0)
    }
    @Test func exactFitDoesNotRoundUp() {
        // 5120 Wh x 0.8 = 4096 Wh usable, for exactly one day
        #expect(BatterySizing.requiredParallel(dailyWh: 4096, days: 1, chemistry: .lifepo4, unit: BatteryUnit(volts: 48, ampHours: 100), system: 48) == 1)
    }
}

@Suite struct ColdVoltageTests {
    let panel = Panel(watts: 450, voc: 50, vmp: 41.5, isc: 11.6, imp: 10.85, vocCoefficient: -0.28)

    @Test func coefficientMethod() { // 50 V x (1 + 0.0028 x 35) = 54.9 V at -10 °C
        #expect(near(PVSizing.coldVoc(panel, minTemp: -10), 54.9)); #expect(near(PVSizing.coldVoc(panel, minTemp: 40), 50))
    }
    @Test(arguments: [(30.0, 1.0), (24, 1.02), (20, 1.02), (10, 1.06), (0, 1.10), (-1, 1.12), (-5, 1.12), (-10, 1.14), (-11, 1.16), (-25, 1.20), (-26, 1.21), (-40, 1.25)])
    func necTable690_7A(temp: Double, factor: Double) { #expect(PVSizing.necTableFactor(minTemp: temp) == factor) }

    @Test func stringLimit() {
        #expect(PVSizing.maxSeries(panel, minTemp: -10, controllerVolts: 150) == 2) // 3 x 54.9 = 164.7 V
        #expect(PVSizing.maxSeries(panel, minTemp: -10, controllerVolts: 164.7) == 3)
        #expect(PVSizing.maxSeries(panel, minTemp: -10, controllerVolts: 164.6) == 2)
    }
    @Test func shortestStringStillChargesInHeat() { // 41.5 x (1 - 0.0035 x 50) = 34.24 V; 56.8 + 5 V needs 2
        #expect(PVSizing.minSeries(panel, maxTemp: 40, chargeVolts: 56.8) == 2)
    }
    @Test func overVoltageIsADanger() {
        var d = SystemDesign.example; d.panelsInSeries = 8; d.panelCount = 8
        #expect(d.evaluate().sizing.first { $0.id == "coldVoc" }?.level == .danger)
    }
    @Test func arrayCurrent() { #expect(near(PVSizing.maxCurrent(panel, parallel: 2), 29)) } // 11.6 x 2 x 1.25
}

@Suite struct CableTests {
    @Test func resistanceOfCopper() { // 1 mm² is 17.24 mΩ/m at 20 °C, 20.6 mΩ/m at 70 °C
        #expect(near(Cables.resistivity(at: 20), 0.017241)); #expect(near(Cables.resistivity(at: 70), 0.02063, 1e-5))
    }
    @Test func voltageDrop() { // 2 x 10 m x 20 A x 0.02063 / 6 mm² = 1.375 V
        #expect(near(Cables.voltageDrop(amps: 20, oneWayMetres: 10, area: 6), 1.375, 0.001))
    }
    @Test func fuseMarginIs125Percent() {
        #expect(Cables.nextFuse(112 * 1.25, .awg) == 150); #expect(Cables.nextFuse(112 * 1.25, .metric) == 160)
        #expect(Cables.nextFuse(16 * 1.25, .awg) == 20); #expect(Cables.nextFuse(700, .awg) == 700)
    }
    @Test func temperatureCorrection() { // NEC 310.15(B)(1), 75 °C column: 0.88 at 40 °C, 0.75 at 50 °C
        #expect(near(Cables.temperatureFactor(ambient: 40, .awg), 0.88, 0.005)); #expect(near(Cables.temperatureFactor(ambient: 50, .awg), 0.75, 0.006))
        #expect(near(Cables.temperatureFactor(ambient: 40, .metric), 0.87, 0.005)); #expect(Cables.temperatureFactor(ambient: 10, .awg) == 1)
    }
    @Test func currentDecidesOnShortRuns() { // 5000 W at 48 V and 93 %: 112 A -> 150 A fuse -> 1/0 AWG
        let c = Cables.size(amps: 112, volts: 51.2, oneWayMetres: 1, dropLimitPercent: 2, ambient: 30, system: .awg)
        #expect(c.label == "1/0 AWG" && c.fuse == 150 && c.fits)
    }
    @Test func voltageDropDecidesOnLongRuns() {
        let near1 = Cables.size(amps: 10, volts: 24, oneWayMetres: 1, dropLimitPercent: 3, ambient: 30, system: .metric)
        let far = Cables.size(amps: 10, volts: 24, oneWayMetres: 20, dropLimitPercent: 3, ambient: 30, system: .metric)
        #expect(near1.label == "1.5 mm²" && far.label == "16 mm²") // 2x20x10x.02063/.72 V = 11.5 mm²
        #expect(far.dropPercent <= 3)
    }
    @Test func largeCurrentsUseParallelCables() {
        let c = Cables.size(amps: 400, volts: 12.8, oneWayMetres: 1, dropLimitPercent: 2, ambient: 30, system: .awg)
        #expect(c.runs > 1 && c.ampacity >= c.fuse && c.fits)
    }
    @Test func impossibleRunsSaySo() { #expect(!Cables.size(amps: 400, volts: 12.8, oneWayMetres: 100, dropLimitPercent: 2, ambient: 30, system: .awg).fits) }

    @Test(arguments: WireSystem.allCases, [5.0, 17, 44, 90, 160, 300, 420])
    func fuseAlwaysProtectsTheCable(system: WireSystem, amps: Double) {
        let c = Cables.size(amps: amps, volts: 48, oneWayMetres: 2, dropLimitPercent: 3, ambient: 45, system: system)
        #expect(c.fuse >= amps * 1.25 - 1e-9); #expect(!c.fits || c.ampacity >= c.fuse)
    }
}

@Suite struct PrechargeTests {
    @Test func resistorEnergyAndTime() { // 56.8 V, 20 mF, 5 A -> 11.36 Ω -> 12 Ω; ½CV² = 32.3 J; 5RC = 1.2 s
        let p = Precharge(volts: 56.8, microfarads: 20000, maxAmps: 5)
        #expect(p.ohms == 12 && near(p.timeConstant, 0.24) && near(p.seconds, 1.2) && near(p.joules, 32.26, 0.01))
        #expect(p.peakAmps <= 5 && p.resistorWatts == 100) // average 26.9 W, doubled, next rating
        #expect(near(p.unprotectedAmps, 2840))
    }
    @Test func e12Series() { #expect(Precharge.nextE12(10) == 10 && Precharge.nextE12(10.1) == 12 && Precharge.nextE12(83) == 100 && Precharge.nextE12(0.45) == 0.47) }
    @Test func chargingCurve() {
        #expect(near(Precharge.volts(at: 0.24, supply: 100, timeConstant: 0.24), 63.21, 0.01)); #expect(Precharge.volts(at: 1.2, supply: 100, timeConstant: 0.24) > 99.3)
    }
}
