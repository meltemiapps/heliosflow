// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

public struct Schematic: Codable, Sendable {
    public struct Node: Codable, Sendable, Identifiable { public var id, kind: String; public var x, y, w, h, lx, ly: Double; public var anchor: String; public var part: String? }
    public struct Wire: Codable, Sendable, Identifiable { public var id, circuit, pole: String; public var points: [Double]; public var part: String? }
    public struct CableLabel: Codable, Sendable { public var circuit: String; public var x, y: Double; public var anchor: String }
    public struct Step: Codable, Sendable { public var title, text, check: String; public var nodes, wires: [String] }
    public var width, height: Double
    public var nodes: [Node]
    public var wires: [Wire]
    public var dots: [Double]
    /// Safety part that each dot belongs to, or an empty string.
    public var dotParts: [String]
    public var cableLabels: [CableLabel]
    public var steps: [Step]
    public static let shared: Schematic = Bundled.json("schematic")

    /// Name and value written next to a part, or what is missing.
    public static func label(_ node: String, _ d: SystemDesign, _ r: Report) -> [String] {
        if let p = Protection(rawValue: node == "earth" ? "earthing" : node), !d.fitted.contains(p) { return [p.absent] }
        let fuse: (Double) -> String = { num($0, 0) + " A" }
        return switch node {
        case "pv": ["\(d.panelCount) × \(num(d.panel.watts, 0)) W"]
        case "pvIsolator": ["Isolator"]
        case "stringFuses": ["Fuses"]
        case "pvSPD": ["DC surge"]
        case "mppt": [d.controller.count > 1 ? "MPPT × \(d.controller.count)" : "MPPT"]
        case "controllerBreaker": ["Breaker", fuse(r.controllerCable.fuse)]
        case "battery": ["\(d.systemVolts) V \(d.chemistry == .lifepo4 ? "LiFePO4" : d.chemistry == .agm ? "AGM" : "Flooded")", "\(num(r.bank.totalWh / 1000)) kWh"]
        case "batteryFuse": [fuse(r.inverterCable.fuse)]
        case "batteryIsolator": ["Isolator"]
        case "precharge": ["Pre-charge"]
        case "bms": [d.chemistry == .lifepo4 ? "BMS" : "Shunt"]
        case "inverter": ["\(num(d.inverter.watts, 0)) W"]
        case "acBreaker": ["Breaker \(fuse(r.acCable.fuse))"]
        case "rcd": ["RCD"]
        case "acSPD": ["AC surge"]
        case "loads": ["\(num(r.acVolts, 0)) V AC"]
        case "earth": ["Earth bar"]
        default: []
        }
    }
    public static func cable(_ circuit: String, _ r: Report) -> CableResult? {
        switch circuit { case "pv": r.pvCable; case "controller": r.controllerCable; case "battery": r.inverterCable; case "ac": r.acCable; default: nil }
    }
    public static func fill(_ text: String, _ d: SystemDesign, _ r: Report) -> String {
        let v = ["batteryFuse": num(r.inverterCable.fuse, 0), "nominal": num(r.bank.nominalVolts), "inverterCable": r.inverterCable.label, "prechargeOhms": num(r.precharge.ohms, 2),
                 "prechargeWatts": num(r.precharge.resistorWatts, 0), "prechargeSeconds": num(max(1, r.precharge.seconds.rounded(.up)), 0), "controllerCable": r.controllerCable.label,
                 "controllerFuse": num(r.controllerCable.fuse, 0), "charge": num(d.chemistry.chargeVolts(d.systemVolts)), "acCable": r.acCable.label, "acFuse": num(r.acCable.fuse, 0),
                 "acVolts": num(r.acVolts, 0), "chemistry": d.chemistry.name, "series": String(d.panelsInSeries), "strings": String(r.strings), "pvCable": r.pvCable.label,
                 "coldVoc": num(r.coldVoc, 0), "maxPV": num(d.controller.maxPVVolts, 0)]
        return v.reduce(text) { $0.replacingOccurrences(of: "{\($1.key)}", with: $1.value) }
    }
}

public struct BOMItem: Codable, Hashable, Sendable, Identifiable {
    public var item: String
    public var specification: String
    public var quantity: String
    public var id: String { item }
}

public enum Export {
    public static func json(_ d: SystemDesign) throws -> Data {
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]; return try e.encode(d)
    }
    public enum ImportError: Error, LocalizedError {
        case newer, unusable
        public var errorDescription: String? { self == .newer ? "This design was made with a newer version of HeliosFlow." : "This file is not a HeliosFlow design." }
    }
    /// Reads a design and refuses values that would break the calculators.
    public static func design(from data: Data) throws -> SystemDesign {
        guard let d = try? JSONDecoder().decode(SystemDesign.self, from: data) else { throw ImportError.unusable }
        guard d.format <= 1 else { throw ImportError.newer }
        let positive = [d.battery.ampHours, d.panel.watts, d.panel.voc, d.panel.vmp, d.panel.isc, d.panel.imp, d.controller.maxPVVolts, d.controller.maxPVAmps, d.controller.maxChargeAmps,
                        d.inverter.watts, d.inverter.efficiency, d.systemEfficiency, d.prechargeAmps]
        guard BatterySizing.systemVoltages.contains(d.systemVolts), d.battery.volts > 0, positive.allSatisfy({ $0 > 0 && $0 < 1e7 }), (0...10000).contains(d.panelCount), (1...100).contains(d.panelsInSeries),
              (0...1000).contains(d.batteryStrings), (1...100).contains(d.controller.count), abs(d.site.latitude) <= 90, abs(d.site.longitude) <= 180, d.loads.count <= 500,
              d.loads.allSatisfy({ $0.watts >= 0 && $0.watts < 1e7 && (0...10000).contains($0.quantity) }) else { throw ImportError.unusable }
        return d
    }

    public static func bom(_ d: SystemDesign, _ r: Report) -> [BOMItem] {
        func amps(_ x: Double) -> String { num(x, 0) + " A" }
        func metres(_ c: CableResult, _ m: Double, _ sets: Int = 1) -> String { "\(num(m * 2 * Double(c.runs * sets), 0)) m" }
        let n = d.controller.count
        var b = [
            BOMItem(item: "Solar panel", specification: "\(num(d.panel.watts, 0)) W, Voc \(num(d.panel.voc)) V, Isc \(num(d.panel.isc, 2)) A", quantity: "\(d.panelCount)"),
            BOMItem(item: "Panel mounting", specification: "Tilt \(num(d.site.tilt, 0))°, facing \(num(d.site.azimuth, 0))° true, rated for local wind and snow", quantity: "\(d.panelCount) panels"),
            BOMItem(item: "MPPT charge controller", specification: "\(num(d.controller.maxPVVolts, 0)) V PV, \(amps(d.controller.maxChargeAmps)), \(d.systemVolts) V", quantity: "\(n)"),
            BOMItem(item: "Battery", specification: "\(d.battery.volts) V class, \(num(d.battery.ampHours, 0)) Ah, \(d.chemistry.name)", quantity: "\(r.bank.units)"),
            BOMItem(item: "Inverter", specification: "\(num(d.inverter.watts, 0)) W pure sine, \(num(d.inverter.surgeWatts, 0)) W surge, \(d.systemVolts) V to \(num(r.acVolts, 0)) V \(d.regionInfo.frequency(longitude: d.site.longitude)) Hz", quantity: "1"),
            BOMItem(item: "Panel cable, two-core total", specification: "\(r.pvCable.label) UV-resistant PV cable", quantity: metres(r.pvCable, d.runs.pv, n)),
            BOMItem(item: "Controller to battery cable", specification: r.controllerCable.label, quantity: metres(r.controllerCable, d.runs.controller, n)),
            BOMItem(item: "Battery to inverter cable", specification: r.inverterCable.label, quantity: metres(r.inverterCable, d.runs.inverter)),
            BOMItem(item: "AC cable", specification: "\(r.acCable.label), line, neutral and earth", quantity: "\(num(d.runs.ac, 0)) m"),
        ]
        func part(_ p: Protection, _ spec: String, _ q: String) { if d.fitted.contains(p) { b.append(BOMItem(item: p.name, specification: spec, quantity: q)) } }
        let v = num(d.chemistry.chargeVolts(d.systemVolts), 0)
        part(.pvIsolator, "DC, at least \(num(r.coldVoc, 0)) V and \(amps(r.pvCable.fuse))", "\(n)")
        if r.stringsPerController >= 3 { part(.stringFuses, "\(amps(r.stringFuse)) gPV, at least \(num(r.coldVoc, 0)) V DC", "\(r.strings * 2)") }
        part(.pvSPD, "Type 2 DC, above \(num(r.coldVoc, 0)) V", "\(n)")
        part(.controllerBreaker, "\(amps(r.controllerCable.fuse)) DC, above \(v) V", "\(n)")
        part(.batteryFuse, "\(amps(r.inverterCable.fuse)) Class T or NH, above \(v) V DC, 20 kA breaking capacity or more", "1")
        part(.batteryIsolator, "DC, \(amps(r.inverterCable.fuse)) or more", "1")
        part(.precharge, "\(num(r.precharge.ohms, 2)) Ω, \(num(r.precharge.resistorWatts, 0)) W wire-wound, with push button", "1")
        if d.chemistry == .lifepo4 { part(.bms, "\(ChargeSettings(d.chemistry, system: d.systemVolts).cells) cells, \(amps(r.inverterCable.fuse)) or more in total", "\(d.batteryStrings)") }
        part(.acBreaker, "\(amps(r.acCable.fuse)), \(num(r.acVolts, 0)) V AC", "1")
        part(.rcd, "30 mA, Type A or better", "1")
        part(.acSPD, "Type 2, \(num(r.acVolts, 0)) V AC", "1")
        part(.earthing, "Earth bar, electrode, bonding cable and clamps to \(d.regionInfo.standard)", "1 set")
        return b
    }
    public static func bomCSV(_ d: SystemDesign) -> String {
        func q(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        return (["Item,Specification,Quantity"] + bom(d, d.evaluate()).map { [$0.item, $0.specification, $0.quantity].map(q).joined(separator: ",") }).joined(separator: "\r\n") + "\r\n"
    }

    static func xml(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
    }
    /// Printable wiring diagram.
    public static func svg(_ d: SystemDesign) -> String {
        let s = Schematic.shared, r = d.evaluate()
        func shown(_ part: String?) -> Bool { part.flatMap(Protection.init).map(d.fitted.contains) ?? true }
        func visible(_ part: String?) -> Bool { shown(part) && (part != "stringFuses" || r.stringsPerController >= 3) }
        let colour = ["positive": "#c62828", "negative": "#1f2a37", "line": "#7a4a1e", "neutral": "#2b6cb0", "earth": "#2e8b3d"]
        var o = "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 -44 \(num(s.width)) \(num(s.height + 74))\" font-family=\"Helvetica, Arial, sans-serif\" font-size=\"9\">\n"
        o += "<!-- SPDX-License-Identifier: GPL-3.0-or-later. Made with HeliosFlow. -->\n<rect x=\"0\" y=\"-44\" width=\"\(num(s.width))\" height=\"\(num(s.height + 74))\" fill=\"#fff\"/>\n"
        o += "<text x=\"12\" y=\"-26\" font-size=\"13\" font-weight=\"bold\">\(xml(d.name))</text><text x=\"12\" y=\"-13\" fill=\"#555\">\(num(r.arrayWatts / 1000, 2)) kWp, \(num(r.bank.totalWh / 1000)) kWh, \(xml(d.regionInfo.standard))</text>\n"
        for w in s.wires where visible(w.part) {
            let p = stride(from: 0, to: w.points.count, by: 2).map { "\(num(w.points[$0])),\(num(w.points[$0 + 1]))" }.joined(separator: " ")
            o += "<polyline points=\"\(p)\" fill=\"none\" stroke=\"\(colour[w.pole]!)\" stroke-width=\"\(w.circuit == "battery" ? 3 : w.circuit == "earth" || w.circuit == "tap" ? 1 : 2)\"/>\n"
        }
        for i in stride(from: 0, to: s.dots.count, by: 2) where s.dotParts[i / 2].isEmpty || shown(s.dotParts[i / 2]) { o += "<circle cx=\"\(num(s.dots[i]))\" cy=\"\(num(s.dots[i + 1]))\" r=\"2.5\"/>\n" }
        o += "<rect x=\"43\" y=\"233\" width=\"10\" height=\"8\" fill=\"#1f2a37\"/><rect x=\"107\" y=\"233\" width=\"10\" height=\"8\" fill=\"#c62828\"/>\n"
        for n in s.nodes {
            let on = visible(n.part)
            if n.part == "stringFuses" && !on { continue }
            o += "<rect x=\"\(num(n.x))\" y=\"\(num(n.y))\" width=\"\(num(n.w))\" height=\"\(num(n.h))\" rx=\"4\" fill=\"\(on ? "#eaf2f8" : "#fff")\" stroke=\"\(on ? "#24506e" : "#c62828")\"\(on ? "" : " stroke-dasharray=\"4 3\"")/>\n"
            for (i, t) in Schematic.label(n.id, d, r).enumerated() {
                o += "<text x=\"\(num(n.lx))\" y=\"\(num(n.ly + Double(i) * 11))\" text-anchor=\"\(n.anchor)\">\(xml(t))</text>\n"
            }
            let inside = ["pv": "Panels", "mppt": "Controller", "inverter": "Inverter", "loads": "Loads"][n.id]
            if let inside { o += "<text x=\"\(num(n.x + n.w / 2))\" y=\"\(num(n.y + n.h / 2 + 3))\" text-anchor=\"middle\" font-weight=\"bold\">\(inside)</text>\n" }
        }
        for l in s.cableLabels { if let c = Schematic.cable(l.circuit, r) { o += "<text x=\"\(num(l.x))\" y=\"\(num(l.y))\" text-anchor=\"\(l.anchor)\" fill=\"#24506e\" font-style=\"italic\">\(xml(c.label))</text>\n" } }
        o += "<text x=\"12\" y=\"\(num(s.height + 20))\" fill=\"#555\" font-size=\"7.5\">Planning drawing. Have a qualified electrician check it against \(xml(d.regionInfo.family == .iec ? "your national rules" : d.regionInfo.standard)) before you build.</text>\n</svg>\n"
        return o
    }
}

public struct Guide: Codable, Sendable, Identifiable {
    public var id, title, icon, summary: String
    public var text: [String]
    public var points: [String]
    public static let all: [Guide] = Bundled.json("guides")
}
