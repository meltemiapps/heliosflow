// SPDX-License-Identifier: GPL-3.0-or-later
import SolarCore
import SwiftUI

struct StudioView: View {
    enum Mode: String, CaseIterable, Identifiable { case flow = "Live flow", wiring = "Wiring", safety = "Safety"; var id: String { rawValue } }
    @Environment(Studio.self) private var studio
    @Binding var tab: Section
    @State private var mode: Mode = {
        let a = ProcessInfo.processInfo.arguments
        return a.firstIndex(of: "-mode").flatMap { a.indices.contains($0 + 1) ? Mode.allCases.first { $0.rawValue.lowercased().hasSuffix(a[a.firstIndex(of: "-mode")! + 1]) } : nil } ?? .flow
    }()
    @State private var sheet: Sheet?
    @State private var enlarged = false
    enum Sheet: String, Identifiable { case designs, export; var id: String { rawValue } }

    var body: some View {
        Page(title: studio.design.name) {
            header
            Card(title: "Circuit and power flow", icon: "bolt") {
                Picker("View", selection: $mode) { ForEach(Mode.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).labelsHidden()
                switch mode {
                case .flow: FlowPanel(enlarged: $enlarged)
                case .wiring: WiringPanel(enlarged: $enlarged)
                case .safety: SafetyPanel(enlarged: $enlarged)
                }
            }
            .overlay(alignment: .topTrailing) {
                Button("Enlarge diagram", systemImage: "arrow.up.left.and.arrow.down.right") { enlarged = true }.labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(Theme.amber).frame(width: 52, height: 50).contentShape(.rect)
            }
        } right: {
            BudgetCard(open: { tab = .calculator })
            Card(title: "Solar tilt and location", icon: "location") {
                let d = studio.design
                Row("Location", place(d.site.latitude, d.site.longitude)); Row("Panels face", facing(d.site.azimuth)); Row("Tilt", num(d.site.tilt, 0) + "°"); Row("Local supply", d.regionInfo.supply)
                Button("Change location", systemImage: "location") { tab = .sun }.buttonStyle(.glass)
            }
            if mode != .safety {
                Card(title: "Design checks", icon: "checklist") { Verdict(report: studio.report); FindingList(findings: studio.report.sizing + studio.report.protection) }
            }
            Note("Results are planning estimates. Have a qualified electrician check the design against your local rules before you build.")
        }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Designs", systemImage: "folder") { sheet = .designs }
                Button("Export", systemImage: "square.and.arrow.up") { sheet = .export }
            }
        }
        .sheet(item: $sheet) { s in
            switch s { case .designs: DesignsSheet(); case .export: ExportSheet() }
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            Image("Logo").resizable().scaledToFit().frame(width: 72, height: 72).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text("HELIOSFLOW").font(.system(.title, weight: .bold)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.6).accessibilityLabel("HeliosFlow")
                Text("Off-grid solar studio").foregroundStyle(Theme.soft)
                Label("Works offline, no tracking", systemImage: "hand.raised").font(.footnote).foregroundStyle(Theme.soft)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 4)
    }
}

struct BudgetCard: View {
    @Environment(Studio.self) private var studio
    var open: (() -> Void)?
    var body: some View {
        let r = studio.report, d = studio.design
        Card(title: "Energy budget", icon: "sun.max") {
            HStack(spacing: 18) {
                ZStack {
                    Circle().stroke(.white.opacity(0.18), lineWidth: 9)
                    Circle().trim(from: 0, to: min(1, r.autonomyDays / max(0.1, d.autonomyDays)))
                        .stroke(LinearGradient(colors: [Theme.amber, Theme.ok], startPoint: .top, endPoint: .bottom), style: StrokeStyle(lineWidth: 9, lineCap: .round)).rotationEffect(.degrees(-90))
                    VStack(spacing: 0) { Text(num(r.autonomyDays)).font(.title2.bold()).monospacedDigit(); Text("days stored").font(.caption2).foregroundStyle(Theme.soft) }.foregroundStyle(Theme.ink)
                }
                .frame(width: 104, height: 104).accessibilityElement(children: .combine)
                VStack(spacing: 8) {
                    Row(d.darkestMonth ? "Darkest month" : "Average day", kWh(r.designProductionWh)); Row("Daily use", kWh(r.load.batteryWh)); Row("Surge margin", num(r.surgeMargin * 100, 0) + " %")
                }
            }
            if let open { Button("Open calculator", systemImage: "plus.forwardslash.minus", action: open).buttonStyle(.glass) }
        }
    }
}

struct FlowPanel: View {
    @Environment(Studio.self) private var studio
    @Binding var enlarged: Bool
    @State private var month = Calendar.current.component(.month, from: .now) - 1
    @State private var hour = 13.0
    @State private var day: [FlowState] = []
    var body: some View {
        let f = day.indices.contains(Int(hour)) ? day[Int(hour)] : studio.design.simulateDay(month: month)[Int(hour)]
        Diagram(circuit: CircuitView(design: studio.design, report: studio.report, flow: f), enlarged: $enlarged)
        HStack {
            Text(String(format: "%02d:00", Int(hour))).monospacedDigit().fontWeight(.semibold)
            Slider(value: $hour, in: 0...23, step: 1) { Text("Hour") }.labelsHidden().accessibilityValue("\(Int(hour)) hours")
            Picker("Month", selection: $month) { ForEach(0..<12, id: \.self) { Text(Calendar.current.shortMonthSymbols[$0]).tag($0) } }.labelsHidden().fixedSize()
        }
        .foregroundStyle(Theme.ink)
        Row("Panels", "\(num(f.pvWatts, 0)) W"); Row(f.batteryWatts >= 0 ? "Battery charging" : "Battery giving", "\(num(abs(f.batteryWatts), 0)) W"); Row("Loads, with inverter loss", "\(num(f.loadWatts, 0)) W")
        if f.shortWatts > 1 { Label("The battery is empty: \(num(f.shortWatts, 0)) W cannot be supplied.", systemImage: "exclamationmark.triangle").foregroundStyle(Theme.alert) }
        Note("Simulated from average sunshine for an average day. Times are solar time.")
            .onChange(of: studio.design, initial: true) { day = studio.design.simulateDay(month: month) }
            .onChange(of: month) { day = studio.design.simulateDay(month: month) }
    }
}

struct WiringPanel: View {
    @Environment(Studio.self) private var studio
    @Binding var enlarged: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var step = 0
    @State private var progress = 0.0
    @State private var playing = false
    @State private var checked: Set<Int> = []
    private let steps = Schematic.shared.steps
    var body: some View {
        let s = steps[step]
        VStack(alignment: .leading, spacing: 8) {
            Text("Step \(step + 1) of \(steps.count)").font(.footnote).foregroundStyle(Theme.soft)
            Text(s.title).font(.title3.weight(.semibold)).foregroundStyle(Theme.ink)
            Text(Schematic.fill(s.text, studio.design, studio.report)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
            Toggle(isOn: Binding(get: { checked.contains(step) }, set: { if $0 { checked.insert(step) } else { checked.remove(step) } })) {
                Label(Schematic.fill(s.check, studio.design, studio.report), systemImage: "checkmark.shield").foregroundStyle(checked.contains(step) ? Theme.ok : Theme.soft).font(.subheadline)
            }
        }
        HStack {
            Button("Previous", systemImage: "chevron.left") { playing = false; go(step - 1) }.disabled(step == 0)
            Spacer()
            Button(playing ? "Pause" : "Play", systemImage: playing ? "pause.fill" : "play.fill") { if !playing && step == steps.count - 1 { go(0) }; playing.toggle() }.mainButton()
            Spacer()
            Button("Next", systemImage: "chevron.right") { playing = false; go(step + 1) }.disabled(step == steps.count - 1)
        }
        .labelStyle(.iconOnly).buttonStyle(.glass).controlSize(.large)
        .task(id: step) { await reveal() }
        .task(id: playing) {
            while playing && !Task.isCancelled {
                try? await Task.sleep(for: .seconds(5)); if Task.isCancelled { return }
                if step < steps.count - 1 { go(step + 1) } else { playing = false }
            }
        }
        Diagram(circuit: CircuitView(design: studio.design, report: studio.report, shownWires: Set(steps[...step].flatMap(\.wires)), fresh: Set(s.wires), progress: progress, freshNodes: Set(s.nodes)), enlarged: $enlarged)
        Note("Practise the order here first. Work on the real system with every isolator off, and leave mains wiring to a qualified person.")
    }
    private func go(_ n: Int) { step = min(steps.count - 1, max(0, n)) }
    private func reveal() async {
        progress = still ? 1 : 0
        while progress < 1 && !Task.isCancelled { try? await Task.sleep(for: .milliseconds(16)); progress = min(1, progress + 0.014) }
    }
}

struct SafetyPanel: View {
    @Environment(Studio.self) private var studio
    @Binding var enlarged: Bool
    var body: some View {
        @Bindable var studio = studio
        Diagram(circuit: CircuitView(design: studio.design, report: studio.report, onTap: { p in toggle(p) }), enlarged: $enlarged)
        Note("Tap a safety part to remove it or put it back, and see what goes wrong without it.")
        Verdict(report: studio.report)
        FindingList(findings: studio.report.protection)
        DisclosureGroup("Parts fitted") {
            VStack { ForEach(Protection.allCases) { p in Toggle(p.name, isOn: Binding(get: { studio.design.fitted.contains(p) }, set: { _ in toggle(p) })) } }.padding(.top, 6)
        }
        .foregroundStyle(Theme.ink)
        Note("Passing these checks does not certify the installation. References are to the rules for \(studio.design.regionInfo.name): \(studio.design.regionInfo.standard).")
    }
    private func toggle(_ p: Protection) { if studio.design.fitted.contains(p) { studio.design.fitted.remove(p) } else { studio.design.fitted.insert(p) } }
}

func place(_ lat: Double, _ lon: Double) -> String { "\(String(format: "%.4f", abs(lat)))° \(lat < 0 ? "S" : "N"), \(String(format: "%.4f", abs(lon)))° \(lon < 0 ? "W" : "E")" }
func facing(_ azimuth: Double) -> String {
    let names = ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"]
    return "True \(names[Int((azimuth / 45).rounded()) % 8]) (\(num(azimuth, 0))°)"
}
