// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import Testing
@testable import SolarCore

@Suite struct DesignTests {
    @Test func exampleIsConsistentAndSafe() {
        let r = SystemDesign.example.evaluate()
        #expect(r.dangers == 0); #expect(r.sizing.allSatisfy { $0.level == .ok || $0.id == "coldBattery" }, "\(r.sizing.filter { $0.level != .ok })")
        #expect(r.protection.allSatisfy { $0.level == .ok })
    }
    @Test(arguments: Protection.allCases) func everyMissingPartIsFlagged(p: Protection) {
        var d = SystemDesign.example; d.panelCount = 12; d.controller.maxPVAmps = 100; d.fitted.remove(p)
        let f = d.evaluate().protection.first { $0.id == p.rawValue }
        #expect(f != nil && f?.level != .ok && f?.reference.isEmpty == false)
    }
    @Test func stringFusesOnlyFromThreeStrings() {
        var d = SystemDesign.example; d.fitted.remove(.stringFuses)
        #expect(d.evaluate().stringsPerController == 2 && d.evaluate().protection.allSatisfy { $0.id != "stringFuses" })
    }
    @Test func leadAcidNeedsNoBMS() {
        var d = SystemDesign.example; d.chemistry = .agm; d.battery = BatteryUnit(volts: 12, ampHours: 200); d.fitted.remove(.bms)
        #expect(d.evaluate().protection.allSatisfy { $0.id != "bms" })
    }
    @Test(arguments: [(51.5, -0.12), (37.77, -122.41), (-33.86, 151.2), (64.1, -21.9), (1.35, 103.8), (-54.8, -68.3)], [Chemistry.lifepo4, .agm])
    func recommendationsPassTheirOwnChecks(place: (Double, Double), chemistry: Chemistry) {
        var d = SystemDesign.example; d.chemistry = chemistry
        if chemistry == .agm { d.battery = BatteryUnit(volts: 12, ampHours: 200) }
        d.move(latitude: place.0, longitude: place.1, region: nil); d.applyRecommendations()
        let bad = d.evaluate().sizing.filter { $0.level != .ok && !["coldBattery", "parallel"].contains($0.id) }
        #expect(bad.isEmpty, "\(bad)")
    }
    @Test func polarNightIsNotReportedAsFine() {
        var d = SystemDesign.example; d.move(latitude: 69.65, longitude: 18.95, region: nil); d.applyRecommendations()
        #expect(d.evaluate().sizing.first { $0.id == "array" }?.level == .warning); #expect(d.site.tilt > 50)
    }
    @Test func emptyDesignDoesNotCrash() {
        var d = SystemDesign.example; d.loads = []; d.panelCount = 0; d.batteryStrings = 0; d.panelsInSeries = 0; d.controller.count = 0
        let r = d.evaluate(); #expect(r.autonomyDays == 0 && r.arrayWatts == 0); _ = d.simulateDay(month: 0); d.applyRecommendations(); _ = d.evaluate()
        #expect(!Export.svg(d).contains("nan"))
    }
    @Test func referencesFollowTheCountry() {
        var d = SystemDesign.example; d.setRegion(.named("US")); #expect(d.wires == .awg && d.inverter.splitPhase && d.evaluate().acVolts == 240)
        #expect(d.evaluate().sizing.first { $0.id == "coldVoc" }?.reference == "NEC 690.7")
        d.setRegion(.named("GB")); #expect(d.wires == .metric && d.evaluate().acVolts == 230 && d.evaluate().protection.first { $0.id == "earthing" }?.reference == "BS 7671 Chapter 54")
    }
    @Test func simulatedDayBalances() {
        let d = SystemDesign.example, r = d.evaluate(), day = d.simulateDay(month: 6)
        #expect(day.count == 24)
        for h in day { #expect(near(h.pvWatts, h.loadWatts + h.batteryWatts, 1e-6)); #expect((0.199...1.0001).contains(h.soc)); #expect(h.pvWatts <= h.availableWatts + 1e-6) }
        #expect(near(day.reduce(0) { $0 + $1.loadWatts + $1.shortWatts }, r.load.batteryWh, 1e-6)); #expect(near(day.last!.soc, day.first!.soc, 0.1))
    }
}

@Suite struct ExportTests {
    @Test func jsonRoundTrip() throws { let d = SystemDesign.example; #expect(try Export.design(from: Export.json(d)) == d) }
    @Test func badFilesAreRefused() throws {
        #expect(throws: Export.ImportError.unusable) { try Export.design(from: Data("{}".utf8)) }
        var d = SystemDesign.example; d.format = 9; let newer = try Export.json(d); #expect(throws: Export.ImportError.newer) { try Export.design(from: newer) }
        d.format = 1; d.systemVolts = 13; let odd = try Export.json(d); #expect(throws: Export.ImportError.unusable) { try Export.design(from: odd) }
    }
    @Test func numbersRoundAsOnTheWeb() { for (x, d, s) in [(0.45, 1, "0.5"), (0.25, 1, "0.2"), (0.35, 1, "0.3"), (0.75, 1, "0.8"), (2.5, 0, "2"), (3.5, 0, "4"), (0.125, 2, "0.12"), (-0.25, 1, "-0.2"), (1e6, 0, "1000000"), (-0.04, 1, "0")] { #expect(num(x, d) == s) } }
    @Test func svgIsWellFormed() {
        var d = SystemDesign.example; d.name = "A & B <\"house\">"; d.fitted.remove(.batteryFuse)
        let s = Export.svg(d); #expect(XMLParser(data: Data(s.utf8)).parse()); #expect(s.contains("No fuse"))
    }
    @Test func bomFollowsTheDesign() {
        let d = SystemDesign.example, b = Export.bom(d, d.evaluate())
        #expect(b.first { $0.item == "Solar panel" }?.quantity == "\(d.panelCount)"); #expect(b.contains { $0.item == "Main battery fuse" && $0.specification.contains("Class T") })
        #expect(Export.bomCSV(d).split(separator: "\r\n").count == b.count + 1); #expect(Set(b.map(\.id)).count == b.count)
    }
    @Test func schematicIsConnected() {
        let s = Schematic.shared, nodes = Set(s.nodes.map(\.id)), wires = Set(s.wires.map(\.id))
        for step in s.steps { #expect(step.nodes.allSatisfy(nodes.contains) && step.wires.allSatisfy(wires.contains)) }
        #expect(Set(s.steps.flatMap(\.wires)) == wires, "every cable is revealed once"); #expect(s.steps.flatMap(\.wires).count == wires.count)
        for p in Protection.allCases { #expect(s.nodes.contains { $0.part == p.rawValue }) }
        for st in s.steps { #expect(!Schematic.fill(st.text + st.check, .example, SystemDesign.example.evaluate()).contains("{")) }
        #expect(s.steps.firstIndex { $0.wires.contains("pv1p") }! > s.steps.firstIndex { $0.wires.contains("ctrl1p") }!, "battery before panels")
    }
}

@Suite struct IntegrationTests {
    @Test func modbusCRC() { // Example from the Modbus over serial line specification: 01 03 00 00 00 0A -> C5 CD
        #expect(Modbus.rtuRead(unit: 1, address: 0, count: 10) == [1, 3, 0, 0, 0, 10, 0xC5, 0xCD])
    }
    @Test func modbusTCP() throws {
        #expect(Modbus.tcpRead(transaction: 7, unit: 100, address: 840, count: 4) == [0, 7, 0, 0, 0, 6, 100, 3, 3, 0x48, 0, 4])
        let r = try Modbus.tcpRegisters([0, 7, 0, 0, 0, 11, 100, 3, 8, 2, 13, 0xFF, 0x9C, 0xFE, 0x0C, 0, 88], transaction: 7, count: 4)
        let v = VictronGX.reading(battery: r, pv: [1200], load: [300, 0, 0])
        #expect(v == LiveReading(batteryVolts: 52.5, batteryAmps: -10, batteryWatts: -500, soc: 88, pvWatts: 1200, loadWatts: 300))
    }
    @Test func modbusErrors() {
        #expect(throws: Modbus.Failure.exception(2)) { try Modbus.tcpRegisters([0, 1, 0, 0, 0, 3, 100, 0x83, 2], transaction: 1, count: 1) }
        #expect(throws: Modbus.Failure.malformed) { try Modbus.tcpRegisters([0, 1, 0], transaction: 1, count: 1) }
        #expect(throws: Modbus.Failure.malformed) { try Modbus.tcpRegisters([0, 2, 0, 0, 0, 5, 100, 3, 2, 0, 1], transaction: 1, count: 1) }
    }
    static func block(_ s: String) -> [UInt8] { let b = Array((s + "\r\nChecksum\t").utf8); return b + [0 &- b.reduce(0, &+)] }
    @Test func veDirect() {
        let good = Self.block("\r\nPID\t0xA060\r\nV\t52480\r\nI\t-1500\r\nVPV\t98000\r\nPPV\t640\r\nSOC\t876")
        let f = VEDirect.parse(good); #expect(f?["PPV"] == "640")
        let r = VEDirect.reading(f!); #expect(r?.batteryVolts == 52.48 && r?.batteryAmps == -1.5 && r?.soc == 87.6 && r?.pvWatts == 640)
        var broken = good; broken[10] ^= 1; #expect(VEDirect.parse(broken) == nil); #expect(VEDirect.parse(broken + good) != nil, "recovers with the next block")
        #expect(VEDirect.parse([]) == nil)
    }
    @Test func bmsRequests() {
        let r = Dictionary(uniqueKeysWithValues: BMSProfile.all.map { ($0.id, $0.request) })
        #expect(r["jbd"] == "DD A5 03 00 FF FD 77"); #expect(r["daly"] == "A5 40 90 08 00 00 00 00 00 00 00 00 7D")
        #expect(r["jk"] == "4E 57 00 13 00 00 00 00 06 03 00 00 00 00 00 00 68 00 00 01 29")
    }
    @Test func chargeSettings() {
        let li = ChargeSettings(.lifepo4, system: 48); #expect(li.cells == 16 && li.absorb == 56 && li.float == 54 && li.inverterCutoff == 48)
        let agm = ChargeSettings(.agm, system: 12); #expect(agm.cells == 6 && agm.absorb == 14.4 && agm.float == 13.5)
    }
    @Test(arguments: HomeAssistant.Source.allCases) func yamlStructure(source: HomeAssistant.Source) {
        let y = HomeAssistant.yaml(.example, source: source, host: "gx.local\n  evil: true")
        #expect(!y.contains("\t") && !y.contains("evil: true")); #expect(y.components(separatedBy: "platform: integration").count == 5)
        #expect(y.contains("method: left") && y.contains("homekit:") && y.contains("unit_prefix: k"))
        #expect(y.contains("modbus:") == (source != .sensors)); if source == .victron { #expect(y.contains("device_address: 100") && y.contains("address: 843") && y.contains("scale: 0.1")) }
        for line in y.split(separator: "\n") { #expect(line.prefix { $0 == " " }.count % 2 == 0) }
    }
}

@Suite struct TypedNumberTests {
    @Test(arguments: [("49.5", 49.5), ("49,5", 49.5), ("-0,12", -0.12), ("\u{2212}0.27", -0.27), ("1,234.5", 1234.5), ("1.234,5", 1234.5), ("51.", 51), (".5", 0.5), (" 12 ", 12)]) func acceptsBothMarks(_ t: (String, Double)) { #expect(typedNumber(t.0) == t.1) }
    @Test(arguments: ["", "-", "abc", "nan", "inf", "0x1F", "1e5"]) func refusesTheRest(_ t: String) { #expect(typedNumber(t) == nil) }
}

@Suite struct StarterTests {
    /// A first design must carry its loads and be safe wherever the person lives, in summer sun or polar night.
    @Test(arguments: [(51.5, -0.12), (37.98, 23.73), (-1.29, 36.82), (-37.81, 144.96), (37.77, -122.41), (35.68, 139.69), (69.65, 18.95)]) func hasNoDangers(_ p: (Double, Double)) {
        let loads = [[Load(name: "Laptop", watts: 60, hoursPerDay: 6)], SystemDesign.example.loads, [Load(name: "Induction hob", watts: 1800, hoursPerDay: 1), Load(name: "Air conditioner", watts: 900, quantity: 2, hoursPerDay: 5, surge: 4)], [Load(name: "Internet router", watts: 12, hoursPerDay: 24, isDC: true)]]
        for l in loads {
            let d = SystemDesign.starter(loads: l, latitude: p.0, longitude: p.1), r = d.evaluate()
            #expect(d.loads == l && d.site.latitude == p.0 && d.name == "My system")
            #expect((r.sizing + r.protection).filter { $0.level == .danger }.map { $0.title + ": " + $0.detail } == [], "\(p) \(l[0].name), \(d.panelCount) panels")
        }
    }
}

/// Inputs and answers shared with the web version. HELIOS_WRITE_VECTORS=1 rewrites the file after an intended change.
@Suite struct SharedVectorTests {
    struct Vector: Codable { var design: SystemDesign; var report: Report; var day: [FlowState]; var svg: String; var yaml: String; var csv: String; var tilts: Sun.Tilts }
    static func designs() -> [SystemDesign] {
        var out = [SystemDesign.example]
        for (i, p) in [(51.5, -0.12), (37.77, -122.41), (-33.86, 151.2), (69.65, 18.95), (35.68, 139.69)].enumerated() {
            var d = SystemDesign.example; d.name = "Place \(i)"; d.chemistry = Chemistry.allCases[i % 3]
            if d.chemistry != .lifepo4 { d.battery = BatteryUnit(volts: 12, ampHours: 200) }
            d.darkestMonth = i != 2; d.move(latitude: p.0, longitude: p.1, region: nil); d.site.azimuth = Double((Int(d.site.azimuth) + i * 25) % 360)
            if i != 1 { d.applyRecommendations() } else { d.panelsInSeries = 6; d.fitted = [.batteryFuse, .rcd]; d.panelCount = 19 }
            out.append(d)
        }
        return out
    }
    @Test func matchTheWebVersion() throws {
        let url = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../web/test/vectors.json").standardized
        let now = Self.designs().enumerated().map { i, d in
            Vector(design: d, report: d.evaluate(), day: d.simulateDay(month: (i * 5) % 12), svg: Export.svg(d), yaml: HomeAssistant.yaml(d, source: HomeAssistant.Source.allCases[i % 4], host: "gx.local"),
                   csv: Export.bomCSV(d), tilts: Sun.bestTilts(horizontal: Climate.at(latitude: d.site.latitude, longitude: d.site.longitude).horizontal, latitude: d.site.latitude))
        }
        let e = JSONEncoder(); e.outputFormatting = [.sortedKeys]
        if ProcessInfo.processInfo.environment["HELIOS_WRITE_VECTORS"] == "1" { try e.encode(now).write(to: url) }
        let saved = try JSONDecoder().decode([Vector].self, from: Data(contentsOf: url))
        #expect(saved.count == now.count)
        for (a, b) in zip(saved, now) { #expect(a.report.sizing == b.report.sizing && a.report.protection == b.report.protection && a.svg == b.svg && a.yaml == b.yaml && a.csv == b.csv); #expect(near(a.report.designProductionWh, b.report.designProductionWh, 1e-6)) }
    }
}
