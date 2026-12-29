// SPDX-License-Identifier: GPL-3.0-or-later
import SolarCore
import SwiftUI

/// Draws the schematic shared with the web version. Coordinates are those of schematic.json.
struct CircuitView: View {
    struct Look { var ink = Theme.ink, soft = Theme.soft, plus = Theme.amber, minus = Theme.cyan, earth = Theme.ok, line = Color(red: 0.93, green: 0.55, blue: 0.42), neutral = Color(red: 0.55, green: 0.68, blue: 1), metal = [Color(red: 0.66, green: 0.75, blue: 0.81), Color(red: 0.30, green: 0.42, blue: 0.50)]
        static let print = Look(ink: .black, soft: Color(white: 0.3), plus: Color(red: 0.78, green: 0.16, blue: 0.16), minus: Color(white: 0.15), earth: Color(red: 0.18, green: 0.55, blue: 0.24), line: Color(red: 0.48, green: 0.29, blue: 0.12), neutral: Color(red: 0.17, green: 0.42, blue: 0.69))
    }
    let design: SystemDesign
    let report: Report
    /// Power to animate, or nil for a still picture.
    var flow: FlowState?
    /// Cables and parts shown so far in the wiring playback, or nil for all. `fresh` are drawn in as `progress` goes from 0 to 1.
    var shownWires: Set<String>?
    var fresh: Set<String> = []
    var progress: Double = 1
    var freshNodes: Set<String> = []
    var look = Look()
    var onTap: ((Protection) -> Void)?
    /// How much larger to draw text than in the printed diagram, or nil to choose by width: a phone needs more.
    var textScale: Double?
    @Environment(\.accessibilityReduceMotion) private var still

    private let s = Schematic.shared
    var ratio: Double { s.width / s.height }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 40, paused: flow == nil || still)) { t in
            Canvas { c, size in
                c.scaleBy(x: size.width / s.width, y: size.height / s.height)
                draw(c, t.date.timeIntervalSinceReferenceDate, textScale ?? min(1.3, max(1, 470 / size.width)))
            }
        }
        .aspectRatio(s.width / s.height, contentMode: .fit)
        .overlay {
            if let onTap {
                GeometryReader { g in
                    let k = g.size.width / s.width
                    ForEach(s.nodes.filter { visible($0) && $0.part != nil }) { n in
                        let p = Protection(rawValue: n.part!)!
                        Button { onTap(p) } label: { Color.clear.contentShape(.rect) }.buttonStyle(.plain)
                            .frame(width: max(44, n.w * k), height: max(44, n.h * k)).position(x: (n.x + n.w / 2) * k, y: (n.y + n.h / 2) * k)
                            .accessibilityLabel(p.name).accessibilityValue(design.fitted.contains(p) ? "Fitted" : "Missing")
                    }
                }
            }
        }
        .accessibilityElement(children: onTap == nil ? .ignore : .contain)
        .accessibilityLabel("Circuit: \(design.panelCount) panels through an isolator to the charge controller, through a breaker to the \(design.systemVolts) volt battery, then through the main fuse and isolator to the inverter, AC breaker, RCD and loads.")
    }

    private func fitted(_ part: String?) -> Bool { part.flatMap(Protection.init).map(design.fitted.contains) ?? true }
    private func visible(_ n: Schematic.Node) -> Bool { n.part != "stringFuses" || report.stringsPerController >= 3 }

    /// Signed power along a cable, in the order of its points.
    private func power(_ w: Schematic.Wire, _ f: FlowState) -> Double {
        let sign: Double = w.pole == "negative" || w.pole == "neutral" ? -1 : 1
        switch w.circuit {
        case "pv", "controller": return f.pvWatts * sign
        case "ac": return f.loadWatts * sign
        case "battery": return (w.id == "bat3p" || w.id == "bat3n" ? f.loadWatts : -f.batteryWatts) * sign
        default: return 0
        }
    }

    private func draw(_ c: GraphicsContext, _ time: Double, _ k: Double) {
        for w in s.wires where fitted(w.part) && (shownWires?.contains(w.id) ?? true) {
            var p = Path(); p.move(to: CGPoint(x: w.points[0], y: w.points[1]))
            for i in stride(from: 2, to: w.points.count, by: 2) { p.addLine(to: CGPoint(x: w.points[i], y: w.points[i + 1])) }
            let colour = switch w.pole { case "positive": look.plus; case "negative": look.minus; case "line": look.line; case "neutral": look.neutral; default: look.earth }
            let width = w.circuit == "battery" ? 3.2 : w.circuit == "earth" || w.circuit == "tap" ? 1.2 : 2.2
            if fresh.contains(w.id) {
                let part = p.trimmedPath(from: 0, to: progress)
                c.stroke(part, with: .color(colour.opacity(0.35)), style: StrokeStyle(lineWidth: width + 5, lineCap: .round, lineJoin: .round))
                c.stroke(part, with: .color(colour), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
                if progress < 1, let tip = part.currentPoint { c.fill(Path(ellipseIn: CGRect(x: tip.x - 4, y: tip.y - 4, width: 8, height: 8)), with: .color(.white)) }
            } else { c.stroke(p, with: .color(colour), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)) }
            if let flow {
                let watts = power(w, flow)
                if abs(watts) > 1 {
                    // Busier cables move faster; the phase runs backwards for reversed flow.
                    let speed = 14 + 40 * min(1, abs(watts) / max(500, report.arrayWatts)), phase = (time * speed).truncatingRemainder(dividingBy: 18) * (watts > 0 ? -1 : 1)
                    c.stroke(p, with: .color(.white), style: StrokeStyle(lineWidth: width * 0.9, lineCap: .round, lineJoin: .round, dash: [0.5, 17.5], dashPhase: phase))
                }
            }
        }
        if shownWires == nil {
            for i in stride(from: 0, to: s.dots.count, by: 2) {
                if s.dotParts[i / 2].isEmpty || fitted(s.dotParts[i / 2]) { c.fill(Path(ellipseIn: CGRect(x: s.dots[i] - 2.4, y: s.dots[i + 1] - 2.4, width: 4.8, height: 4.8)), with: .color(look.ink)) }
            }
        }
        for n in s.nodes where visible(n) { node(c, n, k) }
        for l in s.cableLabels { if let cable = Schematic.cable(l.circuit, report) { text(c, cable.label, l.x, l.y, l.anchor, 9 * k, look.soft) } }
    }

    private func text(_ c: GraphicsContext, _ s: String, _ x: Double, _ y: Double, _ anchor: String, _ size: Double, _ colour: Color, _ weight: Font.Weight = .regular, room: Double = .infinity) {
        func make(_ size: Double) -> GraphicsContext.ResolvedText { c.resolve(Text(s).font(.system(size: size, weight: weight)).foregroundStyle(colour)) }
        // Text that would touch the earth cable on the right, or leave its box, is made smaller.
        let big = make(size), wide = big.measure(in: CGSize(width: 1000, height: 100)).width, room = min(room, anchor == "start" ? self.s.width - 8 - x : .infinity)
        c.draw(wide > room ? make(size * room / wide) : big, at: CGPoint(x: x, y: y - size * 0.35), anchor: anchor == "middle" ? .center : anchor == "end" ? .trailing : .leading)
    }

    private func node(_ c: GraphicsContext, _ n: Schematic.Node, _ k: Double) {
        let on = fitted(n.part), r = CGRect(x: n.x, y: n.y, width: n.w, height: n.h), box = Path(roundedRect: r, cornerRadius: min(7, n.h / 3))
        if freshNodes.contains(n.id) { c.stroke(Path(roundedRect: r.insetBy(dx: -4, dy: -4), cornerRadius: 9), with: .color(look.plus.opacity(0.9)), lineWidth: 2) }
        for (i, t) in Schematic.label(n.id, design, report).enumerated() where !on || !["bms", "rcd", "battery"].contains(n.kind) {
            text(c, t, n.lx, n.ly + Double(i) * 11 * k, n.anchor, 9.5 * k, on ? look.ink : Theme.alert, .medium)
        }
        guard on else {
            c.fill(box, with: .color(Theme.alert.opacity(0.12)))
            c.stroke(box, with: .color(Theme.alert), style: StrokeStyle(lineWidth: 1.4, dash: [4, 3]))
            if n.kind == "bms" || n.kind == "rcd" { return }
            var x = Path(); x.move(to: CGPoint(x: r.midX - 4, y: r.midY - 4)); x.addLine(to: CGPoint(x: r.midX + 4, y: r.midY + 4)); x.move(to: CGPoint(x: r.midX + 4, y: r.midY - 4)); x.addLine(to: CGPoint(x: r.midX - 4, y: r.midY + 4))
            c.stroke(x, with: .color(Theme.alert), lineWidth: 1.6); return
        }
        let metal = GraphicsContext.Shading.linearGradient(Gradient(colors: look.metal), startPoint: CGPoint(x: r.midX, y: r.minY), endPoint: CGPoint(x: r.midX, y: r.maxY)), dark = Theme.deep
        func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ radius: Double, _ colour: Color) { c.fill(Path(roundedRect: CGRect(x: r.minX + x, y: r.minY + y, width: w, height: h), cornerRadius: radius), with: .color(colour)) }
        func line(_ points: [(Double, Double)], _ colour: Color, _ width: Double) { var p = Path(); p.addLines(points.map { CGPoint(x: r.minX + $0.0, y: r.minY + $0.1) }); c.stroke(p, with: .color(colour), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)) }
        func shell() { c.fill(box, with: metal); c.stroke(box, with: .color(.white.opacity(0.7)), lineWidth: 1) }
        switch n.kind {
        case "pv":
            let glow = flow.map { min(1, $0.availableWatts / max(1, report.arrayWatts)) } ?? 0
            for row in 0..<3 { for col in 0..<4 {
                let x = r.minX + 18 + Double(col) * 18 - Double(row) * 6, y = r.minY + 4 + Double(row) * 21
                var q = Path(); q.addLines([CGPoint(x: x, y: y), CGPoint(x: x + 16, y: y), CGPoint(x: x + 10.5, y: y + 19), CGPoint(x: x - 5.5, y: y + 19)]); q.closeSubpath()
                c.fill(q, with: .linearGradient(Gradient(colors: [Color(red: 0.44, green: 0.66, blue: 0.84), Color(red: 0.09, green: 0.23, blue: 0.41)]), startPoint: CGPoint(x: r.minX, y: r.minY), endPoint: CGPoint(x: r.maxX, y: r.maxY)))
                if glow > 0 { c.fill(q, with: .color(Theme.amber.opacity(0.35 * glow))) }
                c.stroke(q, with: .color(Color(red: 0.66, green: 0.85, blue: 0.93)), lineWidth: 0.8)
            } }
        case "breaker", "switch":
            shell(); rect(r.width / 2 - 7, r.height / 2 - 12, 14, 24, 2, dark); rect(r.width / 2 - 5, r.height / 2 - 10, 10, 10, 1.5, look.minus)
        case "fuse":
            c.fill(box, with: .color(Color(red: 0.86, green: 0.92, blue: 0.96))); c.stroke(box, with: .color(dark), lineWidth: 0.8); line([(4, r.height / 2), (r.width - 4, r.height / 2)], Color(red: 0.76, green: 0.34, blue: 0.17), 2)
        case "resistor":
            c.fill(box, with: .color(Color(red: 0.90, green: 0.82, blue: 0.66))); for (i, k) in [Color.brown, .black, .red].enumerated() { rect(8 + Double(i) * 7, 0, 3, r.height, 0, k) }
        case "spd":
            shell(); line([(r.width / 2 + 2, 5), (r.width / 2 - 4, r.height / 2 + 1), (r.width / 2 + 3, r.height / 2 + 1), (r.width / 2 - 2, r.height - 5)], look.plus == Theme.amber ? Color(red: 0.55, green: 0.25, blue: 0) : look.plus, 2)
        case "mppt":
            c.fill(box, with: metal); c.stroke(box, with: .color(Theme.amber), lineWidth: 1.8); rect(9, 9, r.width - 18, 28, 3, Color(red: 0.14, green: 0.26, blue: 0.25))
            if let flow { text(c, "\(num(flow.pvWatts, 0)) W", r.midX, r.minY + 27, "middle", 11 * k, Theme.ok, .semibold, room: r.width - 22) }
            else { line([(15, 30), (26, 22), (36, 26), (50, 14), (65, 20)], Theme.ok, 1.6) }
            rect(18, 46, 10, 10, 5, look.minus); rect(r.width - 28, 46, 10, 10, 5, Theme.amber)
        case "battery":
            rect(13, -7, 10, 8, 2, look.minus); rect(77, -7, 10, 8, 2, look.plus)
            c.fill(box, with: .color(Color(red: 0.13, green: 0.25, blue: 0.36)))
            let level = flow?.soc ?? 0.85, h = (r.height - 8) * level
            c.fill(Path(roundedRect: CGRect(x: r.minX + 4, y: r.maxY - 4 - h, width: r.width - 8, height: h), cornerRadius: 4), with: .linearGradient(Gradient(colors: [Color(red: 0.16, green: 0.52, blue: 0.52), Color(red: 0.55, green: 0.47, blue: 0.22)]), startPoint: CGPoint(x: r.minX, y: r.midY), endPoint: CGPoint(x: r.maxX, y: r.midY)))
            c.stroke(box, with: .color(Color(red: 0.66, green: 0.79, blue: 0.86)), lineWidth: 1.4)
            text(c, "−", r.minX + 18, r.minY + 15, "middle", 13, .white, .bold); text(c, "+", r.minX + 82, r.minY + 15, "middle", 13, .white, .bold)
            let lines = Schematic.label(n.id, design, report) + (flow.map { ["\(num($0.soc * 100, 0)) %"] } ?? [])
            for (i, t) in lines.enumerated() { text(c, t, r.midX, r.minY + 32 + Double(i) * (12 + 2 * k), "middle", (i == 2 ? 12 : 10) * (1 + (k - 1) * 0.7), .white, i == 1 ? .regular : .semibold, room: r.width - 10) }
        case "bms", "rcd":
            shell(); text(c, Schematic.label(n.id, design, report)[0], r.midX, r.midY + 4 * k, "middle", 11 * k, dark, .bold, room: r.width - 8)
        case "inverter":
            shell(); rect(8, 14, r.width - 16, 36, 4, dark)
            var wave = Path(); for i in 0...40 { let x = r.minX + 13 + Double(i) * 0.9, y = r.minY + 32 - 10 * sin(Double(i) / 40 * 4 * .pi); i == 0 ? wave.move(to: CGPoint(x: x, y: y)) : wave.addLine(to: CGPoint(x: x, y: y)) }
            c.stroke(wave, with: .color(Theme.amber), lineWidth: 1.8); text(c, "Inverter", r.midX, r.minY + 67, "middle", 9.5 * k, dark, .bold, room: r.width - 6)
        case "loads":
            var roof = Path(); roof.addLines([CGPoint(x: r.minX, y: r.minY + 20), CGPoint(x: r.midX, y: r.minY), CGPoint(x: r.maxX, y: r.minY + 20)]); roof.closeSubpath()
            c.fill(roof, with: metal); c.fill(Path(CGRect(x: r.minX + 7, y: r.minY + 20, width: r.width - 14, height: r.height - 20)), with: metal)
            if let flow { text(c, "\(num(flow.loadWatts, 0)) W", r.midX, r.minY + 36, "middle", 10 * k, dark, .bold, room: r.width - 16) } else { text(c, "Loads", r.midX, r.minY + 36, "middle", 10 * k, dark, .bold, room: r.width - 16) }
        default:
            c.fill(box, with: .color(look.earth.opacity(0.8))); c.stroke(box, with: .color(.white.opacity(0.5)), lineWidth: 0.8)
        }
    }
}
