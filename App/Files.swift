// SPDX-License-Identifier: GPL-3.0-or-later
import CoreGraphics
import SolarCore
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

enum Files {
    /// Writes a file to share into the temporary folder, replacing an earlier one of the same name.
    static func write(_ name: String, _ data: Data) -> URL? {
        let folder = FileManager.default.temporaryDirectory.appending(path: "Exports"), url = folder.appending(path: name)
        if (try? Data(contentsOf: url)) == data { return url }
        do { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true); try data.write(to: url, options: .atomic); return url } catch { return nil }
    }
    static func safeName(_ s: String) -> String {
        let c = s.map { $0.isLetter || $0.isNumber || $0 == "-" ? $0 : " " }, t = String(c).split(separator: " ").joined(separator: "-")
        return t.isEmpty ? "HeliosFlow" : String(t.prefix(60))
    }

    /// A4 report: diagram, results, checks, parts and wiring steps.
    @MainActor static func pdf(_ d: SystemDesign) -> Data {
        let r = d.evaluate(), out = NSMutableData(), bom = Export.bom(d, r), findings = r.sizing + r.protection
        var box = CGRect(x: 0, y: 0, width: 595, height: 842)
        guard let consumer = CGDataConsumer(data: out), let pdf = CGContext(consumer: consumer, mediaBox: &box, nil) else { return Data() }
        func add(_ v: some View) {
            let page = VStack(alignment: .leading, spacing: 10) {
                HStack { Text(d.name).font(.system(size: 17, weight: .bold)); Spacer(); Text("HeliosFlow").foregroundStyle(.gray) }
                v
                Spacer(minLength: 0)
                Text("Planning estimates. Have a qualified electrician check the design against \(d.regionInfo.standard) before you build.").font(.system(size: 8)).foregroundStyle(.gray)
            }
            .font(.system(size: 10)).foregroundStyle(.black).padding(36).frame(width: 595, height: 842, alignment: .topLeading).background(.white).environment(\.colorScheme, .light)
            ImageRenderer(content: page).render { _, draw in pdf.beginPDFPage(nil); draw(pdf); pdf.endPDFPage() }
        }
        func line(_ a: String, _ b: String) -> some View { HStack(alignment: .firstTextBaseline) { Text(a).foregroundStyle(.gray); Spacer(); Text(b).multilineTextAlignment(.trailing) } }
        add(CircuitView(design: d, report: r, look: .print, textScale: 1).frame(width: 455).frame(maxWidth: .infinity))
        add(VStack(spacing: 5) {
            line("Location", "\(place(d.site.latitude, d.site.longitude)), \(d.regionInfo.name)"); line("Tilt and direction", "\(num(d.site.tilt, 0))°, \(facing(d.site.azimuth))"); line("Local supply", d.regionInfo.supply)
            line("Daily use from the battery", kWh(r.load.batteryWh)); line("Array", "\(d.panelCount) × \(num(d.panel.watts, 0)) W, \(d.panelsInSeries) in series, \(r.strings) strings"); line("Sun hours used", num(r.designSunHours, 2)); line("Production", kWh(r.designProductionWh))
            line("Battery", "\(kWh(r.bank.totalWh)) \(d.chemistry.name), \(num(r.autonomyDays)) days"); line("Cold string voltage", "\(num(r.coldVoc)) V, controller limit \(num(d.controller.maxPVVolts, 0)) V")
            ForEach([("Panel cable", r.pvCable), ("Controller cable", r.controllerCable), ("Battery cable", r.inverterCable), ("AC cable", r.acCable)], id: \.0) { line($0.0, "\($0.1.label), \(num($0.1.fuse, 0)) A, \(num($0.1.dropPercent)) % drop") }
            line("Pre-charge", "\(num(r.precharge.ohms, 2)) Ω, \(num(r.precharge.resistorWatts, 0)) W, \(num(r.precharge.seconds, 2)) s")
            Divider()
            ForEach(d.loads.prefix(16)) { line($0.quantity > 1 ? "\($0.quantity) × \($0.name)" : $0.name, "\(num($0.watts)) W, \(num($0.hoursPerDay)) h, \(num($0.dailyWh, 0)) Wh") }
            if d.loads.count > 16 { line("Other appliances", "\(d.loads.count - 16)") }
        })
        add(VStack(alignment: .leading, spacing: 6) { ForEach(findings) { f in HStack(alignment: .firstTextBaseline) { Text(f.level == .ok ? "OK" : "CHECK").bold().foregroundStyle(f.level == .ok ? .green : .red).frame(width: 40, alignment: .leading); Text("\(Text(f.title).bold()): \(f.detail) \(f.reference)").font(.system(size: 9)) } } })
        add(VStack(alignment: .leading, spacing: 6) { ForEach(bom) { i in HStack(alignment: .firstTextBaseline) { Text(i.item).bold().frame(width: 150, alignment: .leading); Text(i.specification); Spacer(); Text(i.quantity) } } })
        add(VStack(alignment: .leading, spacing: 9) { ForEach(Array(Schematic.shared.steps.enumerated()), id: \.offset) { i, s in VStack(alignment: .leading, spacing: 2) { Text("\(i + 1). \(s.title)").bold(); Text(Schematic.fill(s.text, d, r)); Text("☐ " + Schematic.fill(s.check, d, r)).foregroundStyle(.gray) } } })
        pdf.closePDF()
        return out as Data
    }
}

struct ExportSheet: View {
    @Environment(Studio.self) private var studio
    @Environment(\.dismiss) private var dismiss
    @State private var files: [(name: String, icon: String, url: URL)] = []
    var body: some View {
        NavigationStack {
            List {
                SwiftUI.Section {
                    ForEach(files, id: \.name) { f in ShareLink(item: f.url) { Label(f.name, systemImage: f.icon) } }
                    if files.isEmpty { ProgressView() }
                } footer: { Text("Files are made on this device. They contain the location in your design.") }
            }
            .navigationTitle("Export").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task {
                await Task.yield()
                let d = studio.design, n = Files.safeName(d.name)
                files = [("Full report (PDF)", "doc.richtext", n + ".pdf", Files.pdf(d)), ("Wiring diagram (SVG)", "point.3.connected.trianglepath.dotted", n + ".svg", Data(Export.svg(d).utf8)),
                         ("Parts list (CSV)", "tablecells", n + "-parts.csv", Data(Export.bomCSV(d).utf8)), ("Design file (JSON)", "curlybraces", n + ".json", (try? Export.json(d)) ?? Data())]
                    .compactMap { t in Files.write(t.2, t.3).map { (t.0, t.1, $0) } }
            }
        }
        #if os(macOS)
        .frame(width: 420, height: 340)
        #else
        .presentationDetents([.medium])
        #endif
    }
}

struct DesignsSheet: View {
    @Environment(Studio.self) private var studio
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \SavedDesign.updated, order: .reverse) private var saved: [SavedDesign]
    @State private var importing = false
    @State private var problem: String?
    @State private var deleting: SavedDesign?
    var body: some View {
        @Bindable var studio = studio
        NavigationStack {
            List {
                SwiftUI.Section("Open design") { TextField("Name", text: $studio.design.name) }
                SwiftUI.Section("All designs") {
                    ForEach(saved) { s in
                        Button { do { try studio.open(s); dismiss() } catch { problem = error.localizedDescription } } label: {
                            HStack { VStack(alignment: .leading) { Text(s.name.isEmpty ? "Untitled" : s.name); Text(s.updated, format: .dateTime.day().month().year().hour().minute()).font(.footnote).foregroundStyle(.secondary) }; Spacer(); if s === studio.current { Image(systemName: "checkmark") } }.contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .swipeActions { Button("Delete", systemImage: "trash", role: .destructive) { deleting = s } }
                        .contextMenu { Button("Delete", systemImage: "trash", role: .destructive) { deleting = s } }
                    }
                }
                SwiftUI.Section {
                    Button("New design", systemImage: "plus") { var d = studio.design; d.name = "New design"; d.loads = []; studio.add(d); dismiss() }
                    Button("Duplicate this design", systemImage: "plus.square.on.square") { var d = studio.design; d.name += " copy"; studio.add(d); dismiss() }
                    Button("Example house", systemImage: "house") { studio.add(.example); dismiss() }
                    Button("Import a design file", systemImage: "square.and.arrow.down") { importing = true }
                }
            }
            .navigationTitle("Designs").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                do {
                    let u = try result.get(), open = u.startAccessingSecurityScopedResource(); defer { if open { u.stopAccessingSecurityScopedResource() } }
                    studio.add(try Export.design(from: Data(contentsOf: u))); dismiss()
                } catch { problem = error.localizedDescription }
            }
            .alert("Cannot open this design", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) { Button("OK") {} } message: { Text(problem ?? "") }
            .confirmationDialog("Delete “\(deleting?.name ?? "")”? This cannot be undone.", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
                Button("Delete", role: .destructive) { if let d = deleting { studio.delete(d) }; deleting = nil }
            }
        }
        #if os(macOS)
        .frame(width: 440, height: 520)
        #endif
    }
}
