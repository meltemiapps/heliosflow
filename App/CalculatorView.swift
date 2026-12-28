// SPDX-License-Identifier: GPL-3.0-or-later
import SolarCore
import SwiftUI

struct CalculatorView: View {
    @Environment(Studio.self) private var studio
    @State private var editing: Load?
    @State private var confirm = false

    static let presets: [Load] = [
        Load(name: "Fridge freezer", watts: 100, hoursPerDay: 10, surge: 5), Load(name: "LED light", watts: 9, hoursPerDay: 5), Load(name: "Laptop", watts: 60, hoursPerDay: 6),
        Load(name: "Phone charger", watts: 15, hoursPerDay: 2), Load(name: "Television", watts: 80, hoursPerDay: 4), Load(name: "Internet router", watts: 12, hoursPerDay: 24, isDC: true),
        Load(name: "Starlink dish", watts: 75, hoursPerDay: 12), Load(name: "Water pump", watts: 750, hoursPerDay: 1, surge: 3), Load(name: "Washing machine", watts: 500, hoursPerDay: 1, surge: 3),
        Load(name: "Microwave oven", watts: 1200, hoursPerDay: 0.3, surge: 1.5), Load(name: "Induction hob", watts: 1800, hoursPerDay: 1), Load(name: "Kettle", watts: 2000, hoursPerDay: 0.2),
        Load(name: "Ceiling fan", watts: 45, hoursPerDay: 8, surge: 1.5), Load(name: "Air conditioner", watts: 900, hoursPerDay: 5, surge: 4), Load(name: "DC fridge", watts: 50, hoursPerDay: 9, surge: 3, isDC: true),
        Load(name: "Inverter idle use", watts: 25, hoursPerDay: 24),
    ]

    var body: some View {
        @Bindable var studio = studio
        let r = studio.report
        Page(title: "Calculator") {
            BudgetCard()
            loads
            Card(title: "Battery bank", icon: "battery.75percent") {
                Choice("Chemistry", selection: Binding(get: { studio.design.chemistry }, set: setChemistry)) { ForEach(Chemistry.allCases) { Text($0.name).tag($0) } }
                Text("System voltage").foregroundStyle(Theme.soft).accessibilityHidden(true)
                Picker("System voltage", selection: Binding(get: { studio.design.systemVolts }, set: setVolts)) { ForEach(BatterySizing.systemVoltages, id: \.self) { Text("\($0) V").tag($0) } }.pickerStyle(.segmented).labelsHidden()
                Choice("One battery", selection: $studio.design.battery.volts) { ForEach([2, 6, 12, 24, 48].filter { studio.design.systemVolts % $0 == 0 }, id: \.self) { Text("\($0) V").tag($0) } }
                Fields {
                    NumberField("Capacity of one battery", $studio.design.battery.ampHours, unit: "Ah", in: 1...5000, digits: 0)
                    NumberField("Batteries in parallel", $studio.design.batteryStrings, in: 0...50)
                    NumberField("Days without sun", $studio.design.autonomyDays, unit: "days", in: 0.5...30, digits: 1)
                }
                Row("Bank", "\(r.bank.series) in series × \(r.bank.parallel) in parallel")
                Row("Stored", "\(num(r.bank.ampHours, 0)) Ah, \(kWh(r.bank.totalWh))")
                Row("Usable at \(num(studio.design.chemistry.depthOfDischarge * 100, 0)) %", kWh(r.bank.usableWh))
                Row("Needed", "\(kWh(r.requiredBatteryWh)), \(r.requiredStrings) in parallel")
            }
            Card(title: "Inverter", icon: "waveform.path") {
                Fields {
                    NumberField("Continuous power", $studio.design.inverter.watts, unit: "W", in: 50...100000, digits: 0)
                    NumberField("Surge power", $studio.design.inverter.surgeWatts, unit: "W", in: 50...300000, digits: 0)
                    NumberField("Efficiency", percent($studio.design.inverter.efficiency), unit: "%", in: 50...99, digits: 1)
                    NumberField("Input capacitors", $studio.design.inverter.microfarads, unit: "µF", in: 0...1000000, digits: 0)
                }
                if studio.design.regionInfo.highVolts != nil { Toggle("Two-line output (\(studio.design.regionInfo.volts)/\(studio.design.regionInfo.highVolts!) V)", isOn: $studio.design.inverter.splitPhase) }
                Row("Everything on", "\(num(r.load.acWatts, 0)) W"); Row("Recommended", "\(num(r.requiredInverterWatts, 0)) W or more"); Row("Largest start", "\(num(r.load.surgeWatts, 0)) W")
            }
        } right: {
            Card(title: "Size it for me", icon: "wand.and.stars") {
                Text("Choose panels, batteries, inverter and controllers that carry your loads at your location.").foregroundStyle(Theme.soft)
                Button("Use recommended sizes") { confirm = true }.buttonStyle(.glassProminent).foregroundStyle(Theme.deep).disabled(studio.design.loads.isEmpty)
                    .confirmationDialog("Replace the current panels, batteries, inverter and controller?", isPresented: $confirm, titleVisibility: .visible) { Button("Use recommended sizes") { studio.design.applyRecommendations() } }
            }
            Card(title: "Solar panels", icon: "square.grid.3x3") {
                Fields {
                    NumberField("Power", $studio.design.panel.watts, unit: "W", in: 1...1000, digits: 0)
                    NumberField("Open-circuit Voc", $studio.design.panel.voc, unit: "V", in: 1...200)
                    NumberField("Working Vmp", $studio.design.panel.vmp, unit: "V", in: 1...200)
                    NumberField("Short-circuit Isc", $studio.design.panel.isc, unit: "A", in: 0.1...40)
                    NumberField("Working Imp", $studio.design.panel.imp, unit: "A", in: 0.1...40)
                    NumberField("Voc per °C", $studio.design.panel.vocCoefficient, unit: "%", in: -1...0, digits: 3)
                    NumberField("Power per °C", $studio.design.panel.powerCoefficient, unit: "%", in: -1...0, digits: 3)
                    NumberField("Panels", $studio.design.panelCount, in: 0...1000)
                    NumberField("Panels in series", $studio.design.panelsInSeries, in: 1...40)
                    NumberField("Yield after losses", percent($studio.design.systemEfficiency), unit: "%", in: 30...95, digits: 0)
                }
                Toggle("Size for the darkest month", isOn: $studio.design.darkestMonth)
                Row("Array", "\(num(r.arrayWatts / 1000, 2)) kWp"); Row("Needed", "\(num(r.requiredArrayWatts / 1000, 2)) kWp, \(r.requiredPanels) panels")
                Row("Sun hours used", num(r.designSunHours, 2))
            }
            Card(title: "MPPT and cold voltage", icon: "thermometer.snowflake") {
                Fields {
                    NumberField("Controller limit", $studio.design.controller.maxPVVolts, unit: "V", in: 10...1500, digits: 0)
                    NumberField("Largest PV current", $studio.design.controller.maxPVAmps, unit: "A", in: 1...500, digits: 0)
                    NumberField("Charge current", $studio.design.controller.maxChargeAmps, unit: "A", in: 1...500, digits: 0)
                    NumberField("Controllers", $studio.design.controller.count, in: 1...20)
                    NumberField("Coldest temperature", $studio.design.site.minTemp, unit: "°C", in: -80...25, digits: 0)
                    NumberField("Hottest temperature", $studio.design.site.maxTemp, unit: "°C", in: 0...60, digits: 0)
                }
                Row("String voltage in the cold", "\(num(r.coldVoc)) V"); Row("By NEC table 690.7(A)", "\(num(r.necTableVoc)) V"); Row("Panels in series", "\(r.minSeries) to \(r.maxSeries)")
                FindingList(findings: r.sizing.filter { ["coldVoc", "hotVmp", "strings", "pvAmps", "chargeAmps"].contains($0.id) })
            }
            Card(title: "Cables and fuses", icon: "cable.connector") {
                Picker("Cable sizes", selection: $studio.design.wires) { ForEach(WireSystem.allCases) { Text($0.name).tag($0) } }.pickerStyle(.segmented).labelsHidden()
                Fields {
                    NumberField("Panels to controller", $studio.design.runs.pv, unit: "m", in: 0.1...500, digits: 1)
                    NumberField("Controller to battery", $studio.design.runs.controller, unit: "m", in: 0.1...100, digits: 1)
                    NumberField("Battery to inverter", $studio.design.runs.inverter, unit: "m", in: 0.1...50, digits: 1)
                    NumberField("Inverter to loads", $studio.design.runs.ac, unit: "m", in: 0.1...500, digits: 1)
                    NumberField("Air around cables", $studio.design.site.cableTemp, unit: "°C", in: -20...60, digits: 0)
                }
                cable("Panels", r.pvCable); cable("Controller", r.controllerCable); cable("Battery and inverter", r.inverterCable); cable("AC", r.acCable)
                Note("One-way lengths, copper. Fuses have a 25 % margin, and every cable can carry its fuse rating at this temperature.")
            }
            Card(title: "Capacitor pre-charge", icon: "bolt.badge.clock") {
                Fields { NumberField("Highest current", $studio.design.prechargeAmps, unit: "A", in: 0.5...100, digits: 1) }
                Row("Resistor", "\(num(r.precharge.ohms, 2)) Ω, \(num(r.precharge.resistorWatts, 0)) W"); Row("Hold for", "\(num(r.precharge.seconds, 2)) s"); Row("Energy absorbed", "\(num(r.precharge.joules)) J")
                Row("Surge without it", "about \(num((r.precharge.unprotectedAmps / 100).rounded() * 100, 0)) A")
                Note("The surge assumes 20 mΩ of cable and battery resistance. Ask the inverter maker for the capacitor value if the data sheet leaves it out.")
            }
            if studio.saveFailed { Note("Changes could not be saved on this device.") }
        }
        .foregroundStyle(Theme.ink)
        .sheet(item: $editing) { l in LoadSheet(load: l, isNew: !studio.design.loads.contains { $0.id == l.id }) }
    }

    private var loads: some View {
        Card(title: "What you want to run", icon: "list.bullet.rectangle") {
            if studio.design.loads.isEmpty { Text("Add your appliances to start.").foregroundStyle(Theme.soft) }
            ForEach(studio.design.loads) { l in
                Button { editing = l } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(l.quantity > 1 ? "\(l.quantity) × \(l.name)" : l.name).fontWeight(.medium)
                            Text("\(num(l.watts)) W, \(num(l.hoursPerDay)) h a day\(l.isDC ? ", DC" : "")").font(.footnote).foregroundStyle(Theme.soft)
                        }
                        Spacer(); Text(kWh(l.dailyWh)).monospacedDigit(); Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Theme.soft).accessibilityHidden(true)
                    }
                    .frame(minHeight: 44).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .contextMenu { Button("Delete", systemImage: "trash", role: .destructive) { studio.design.loads.removeAll { $0.id == l.id } } }
            }
            Menu {
                Button("Something else") { editing = Load(name: "", watts: 100, hoursPerDay: 1) }
                ForEach(Self.presets) { p in Button(p.name) { var n = p; n.id = UUID(); editing = n } }
            } label: { Label("Add appliance", systemImage: "plus") }.buttonStyle(.glass).fixedSize()
        }
    }

    private func cable(_ name: String, _ c: CableResult) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Row(name, c.fits ? c.label : "None fits")
            Text("\(num(c.amps)) A, \(num(c.fuse, 0)) A fuse, \(num(c.dropVolts, 2)) V (\(num(c.dropPercent)) %) lost").font(.footnote).foregroundStyle(c.fits ? Theme.soft : Theme.alert)
        }
        .accessibilityElement(children: .combine)
    }
    private func percent(_ b: Binding<Double>) -> Binding<Double> { Binding(get: { (b.wrappedValue * 1000).rounded() / 10 }, set: { b.wrappedValue = $0 / 100 }) }
    private func setChemistry(_ c: Chemistry) {
        var d = studio.design; d.chemistry = c
        if c == .lifepo4 { if d.battery.volts < 12 { d.battery.volts = 12 }; d.fitted.insert(.bms) }
        studio.design = d
    }
    private func setVolts(_ v: Int) {
        var d = studio.design; d.systemVolts = v
        if v % d.battery.volts != 0 || d.battery.volts >= 24 { d.battery.volts = d.chemistry == .lifepo4 ? v : 12 }
        studio.design = d
    }
}

struct LoadSheet: View {
    @Environment(Studio.self) private var studio
    @Environment(\.dismiss) private var dismiss
    @State var load: Load
    let isNew: Bool
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    TextField("Name", text: $load.name).textFieldStyle(.plain).padding(.horizontal, 12).frame(minHeight: 44).background(.black.opacity(0.25), in: .rect(cornerRadius: 12))
                    Fields {
                        NumberField("Power of one", $load.watts, unit: "W", in: 0...100000, digits: 1); NumberField("How many", $load.quantity, in: 1...1000)
                        NumberField("Hours a day", $load.hoursPerDay, unit: "h", in: 0...24); NumberField("Starting surge", $load.surge, unit: "×", in: 1...10, digits: 1)
                    }
                    Toggle("Runs on battery DC, without the inverter", isOn: $load.isDC)
                    Row("Energy a day", "\(num(load.dailyWh, 0)) Wh")
                    Note("Motors and compressors need 3 to 7 times their power to start. Electronics and heaters need 1.")
                    if !isNew { Button("Delete appliance", systemImage: "trash", role: .destructive) { studio.design.loads.removeAll { $0.id == load.id }; dismiss() } }
                }
                .padding(20).foregroundStyle(Theme.ink)
            }
            .background(Theme.navy).navigationTitle(isNew ? "Add appliance" : "Edit appliance")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        load.name = load.name.trimmingCharacters(in: .whitespacesAndNewlines); if load.name.isEmpty { load.name = "Appliance" }
                        if let i = studio.design.loads.firstIndex(where: { $0.id == load.id }) { studio.design.loads[i] = load } else { studio.design.loads.append(load) }
                        dismiss()
                    }
                }
            }
        }
        #if os(macOS)
        .frame(width: 460, height: 460)
        #else
        .presentationDetents([.medium, .large])
        #endif
    }
}
