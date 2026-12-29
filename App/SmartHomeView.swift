// SPDX-License-Identifier: GPL-3.0-or-later
import SolarCore
import SwiftUI

struct SmartHomeView: View {
    @Environment(Studio.self) private var studio
    @AppStorage("gxHost") private var host = ""
    @State private var source = HomeAssistant.Source.victron
    @State private var reading: LiveReading?
    @State private var problem: String?
    @State private var live = false
    @State private var bms = "jk"
    @State private var unit = 1
    @State private var address = 0
    @State private var count = 2

    var body: some View {
        Page(title: "Smart Home") {
            Card(title: "Victron GX, live", icon: "dot.radiowaves.left.and.right") {
                Label(reading != nil && live ? "Connected" : live ? "Connecting" : "Not connected", systemImage: reading != nil && live ? "checkmark.circle" : "circle.dashed").fontWeight(.semibold).foregroundStyle(reading != nil && live ? Theme.ok : Theme.amber)
                HStack {
                    TextField("Address, such as 192.168.1.50", text: $host).textFieldStyle(.plain).autocorrectionDisabled().padding(.horizontal, 12).frame(minHeight: 44).background(Theme.deep.opacity(0.6), in: .rect(cornerRadius: 12))
                    #if os(iOS)
                        .textInputAutocapitalization(.never).keyboardType(.URL)
                    #endif
                    Button(live ? "Stop" : "Connect") { live.toggle() }.mainButton().disabled(host.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                if let r = reading, live {
                    Row("Solar", "\(num(r.pvWatts, 0)) W"); Row("House", "\(num(r.loadWatts, 0)) W"); Row(r.batteryWatts >= 0 ? "Battery charging" : "Battery giving", "\(num(abs(r.batteryWatts), 0)) W, \(num(r.batteryVolts)) V"); Row("Battery charge", "\(num(r.soc, 0)) %")
                }
                if let problem { Text(problem).font(.subheadline).foregroundStyle(Theme.alert) }
                Note("Reads a Cerbo GX or other GX device straight over your own network. On the GX, turn on Settings, Integrations, Modbus TCP. HeliosFlow only reads and never changes a setting.")
            }
            Card(title: "Home Assistant", icon: "house.badge.wifi") {
                Text("A ready package with sensors, energy totals (Riemann sums), daily meters and a bridge to Apple Home.").foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
                Choice("Data from", selection: $source) { ForEach(HomeAssistant.Source.allCases) { Text($0.name).tag($0) } }
                CodeBox(name: "heliosflow.yaml", text: HomeAssistant.yaml(studio.design, source: source, host: host))
                Note("Save it as config/packages/heliosflow.yaml, check the configuration, then restart Home Assistant.")
            }
            Card(title: "Apple Home and Matter", icon: "homekit") {
                Text("Apple Home has no solar or battery-bank accessory, so HeliosFlow reaches it through Home Assistant.").foregroundStyle(Theme.soft)
                bullet("The package above shares two sensors: Battery low and Spare solar. They appear in Apple Home as occupancy sensors.")
                bullet("In the Home app, add an accessory and enter the code that Home Assistant shows under Notifications.")
                bullet("Use them in automations, such as starting a water heater when Spare solar is detected.")
                bullet("Matter smart plugs can be added to Home Assistant and to Apple Home at the same time, and work without the internet.")
                Note("HeliosFlow itself does not connect to Apple Home.")
            }
        } right: {
            Card(title: "Battery management", icon: "battery.100percent.bolt") {
                Choice("BMS", selection: $bms) { ForEach(BMSProfile.all) { Text($0.name).tag($0.id) } }
                let p = BMSProfile.all.first { $0.id == bms }!, c = ChargeSettings(studio.design.chemistry, system: studio.design.systemVolts)
                Row("Port", p.port); Row("Protocol", p.protocolName)
                Text("Request: \(p.request)").font(.footnote.monospaced()).foregroundStyle(Theme.cyan).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                CodeBox(name: "battery-bms.yaml", text: p.esphome)
                Divider()
                Text("Charge settings to start from").fontWeight(.medium)
                Row("Cells in series", "\(c.cells)"); Row("Absorption", "\(num(c.absorb)) V"); Row("Float", "\(num(c.float)) V"); Row("Inverter cut-off", "\(num(c.inverterCutoff)) V")
                if c.bmsHigh > 0 { Row("BMS limits for one cell", "\(num(c.bmsLow, 2)) to \(num(c.bmsHigh, 2)) V") }
                Note("The battery maker's own values come first.")
            }
            Card(title: "Modbus RTU request", icon: "cable.connector.horizontal") {
                Fields { NumberField("Unit", $unit, in: 1...247); NumberField("First register", $address, in: 0...65535); NumberField("Registers", $count, in: 1...125) }
                Text(Modbus.rtuRead(unit: UInt8(unit), address: UInt16(address), count: UInt16(count)).map { String(format: "%02X", $0) }.joined(separator: " ")).font(.body.monospaced()).foregroundStyle(Theme.cyan).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                Note("Function 3, read holding registers, with the CRC at the end. Use it to test an inverter over RS485.")
            }
            Card(title: "Where your data goes", icon: "hand.raised") {
                Text("Nowhere. There is no account, server, analytics or advertising. HeliosFlow uses the network only when you press Connect, and only to the address you typed.").foregroundStyle(Theme.soft)
            }
        }
        .foregroundStyle(Theme.ink)
        .onChange(of: host) { live = false }
        .onDisappear { live = false }
        .task(id: live) {
            reading = nil; if live { problem = nil }
            while live && !Task.isCancelled {
                do { let r = try await GXClient.read(host: host.trimmingCharacters(in: .whitespaces), port: port); if Task.isCancelled { return }; reading = r; problem = nil }
                catch { if Task.isCancelled { return }; problem = error.localizedDescription; live = false; return }
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }
    /// Port 502, unless a test asks for another one.
    private var port: UInt16 { let a = ProcessInfo.processInfo.arguments; return a.firstIndex(of: "-gxport").flatMap { a.indices.contains($0 + 1) ? UInt16(a[$0 + 1]) : nil } ?? VictronGX.port }
    private func bullet(_ s: String) -> some View { HStack(alignment: .firstTextBaseline) { Image(systemName: "circle.fill").font(.system(size: 5)).foregroundStyle(Theme.amber); Text(s) }.accessibilityElement(children: .combine) }
}

struct CodeBox: View {
    let name: String, text: String
    @State private var copied = false
    var body: some View {
        ScrollView { Text(text).font(.caption.monospaced()).foregroundStyle(Theme.ink).textSelection(.enabled).fixedSize(horizontal: false, vertical: true).padding(10).frame(maxWidth: .infinity, alignment: .leading) }
            .frame(height: 190).background(Theme.deep.opacity(0.7), in: .rect(cornerRadius: 12))
        HStack {
            Button(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc") {
                #if os(iOS)
                UIPasteboard.general.string = text
                #else
                NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string)
                #endif
                copied = true
            }
            if let u = Files.write(name, Data(text.utf8)) { ShareLink(item: u) { Label("Share file", systemImage: "square.and.arrow.up") } }
        }
        .buttonStyle(.glass).onChange(of: text) { copied = false }
    }
}
