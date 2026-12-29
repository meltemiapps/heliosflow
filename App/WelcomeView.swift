// SPDX-License-Identifier: GPL-3.0-or-later
import SolarCore
import SwiftUI

/// Shown once, before anything is saved: a first design from the person's own place and appliances.
struct WelcomeView: View {
    @Environment(Studio.self) private var studio
    @State private var locator = Locator()
    @State private var latitude = 0.0
    @State private var longitude = 0.0
    @State private var located = false
    @State private var typing = false
    @State private var counts: [UUID: Int] = [:]
    private var placed: Bool { located || latitude != 0 || longitude != 0 }
    private var loads: [Load] {
        CalculatorView.presets.compactMap { p in
            guard let n = counts[p.id], n > 0 else { return nil }
            var l = p; l.id = UUID(); l.quantity = n; return l
        }
    }

    var body: some View {
        NavigationStack {
            Page(title: "Welcome") {
                Text("Tell HeliosFlow where the system will be and what it will run. It then chooses panels, batteries and an inverter, and you can change everything later.")
                    .foregroundStyle(Theme.ink).frame(maxWidth: .infinity, alignment: .leading)
                Card(title: "1. Your location", icon: "location") {
                    Button { locator.locate { latitude = $0; longitude = $1; located = true } } label: { if locator.busy { ProgressView().controlSize(.small) } else { Label("Use my location", systemImage: "location.fill") } }
                        .mainButton().disabled(locator.busy)
                    if let p = locator.problem { Text(p).font(.subheadline).foregroundStyle(Theme.alert) }
                    DisclosureGroup("Type coordinates instead", isExpanded: $typing) {
                        Fields {
                            NumberField("Latitude (south is negative)", $latitude, unit: "°", in: -90...90, digits: 4)
                            NumberField("Longitude (west is negative)", $longitude, unit: "°", in: -180...180, digits: 4)
                        }
                        .padding(.top, 6)
                    }
                    if placed {
                        let r = Region.at(latitude: latitude, longitude: longitude) ?? .other
                        Row("Location", place(latitude, longitude)); Row("Country", r.name); Row("Local supply", r.supply)
                    }
                    Note("Your position stays on this device.")
                }
            } right: {
                Card(title: "2. What you want to run", icon: "list.bullet.rectangle") {
                    ForEach(CalculatorView.presets) { p in
                        let n = counts[p.id] ?? 0
                        Stepper(value: Binding(get: { n }, set: { counts[p.id] = $0 }), in: 0...50) {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) { Text(p.name).fontWeight(.medium); Text("\(num(p.watts)) W, \(num(p.hoursPerDay)) h a day").font(.footnote).foregroundStyle(Theme.soft) }
                                Spacer(minLength: 8)
                                if n > 0 { Text("\(n)").fontWeight(.semibold).monospacedDigit().foregroundStyle(Theme.amber) }
                            }
                        }
                        .accessibilityLabel(p.name).accessibilityValue("\(n)")
                    }
                    Note("Typical values. Change the power and hours, or add other appliances, in the calculator.")
                }
            }
            .foregroundStyle(Theme.ink)
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    if !placed || loads.isEmpty { Text(!placed && loads.isEmpty ? "Add your location and at least one appliance." : placed ? "Add at least one appliance." : "Add your location.").font(.footnote).foregroundStyle(Theme.soft) }
                    Button { studio.begin(.starter(loads: loads, latitude: latitude, longitude: longitude)) } label: { Text("Create my design").frame(maxWidth: 340) }.mainButton().controlSize(.large).disabled(!placed || loads.isEmpty)
                    Button("Look at an example house") { studio.begin(.example) }.foregroundStyle(Theme.cyan).buttonStyle(.plain).frame(minHeight: 36)
                }
                .padding(.horizontal, 16).padding(.top, 10).frame(maxWidth: .infinity).background(Theme.navy.opacity(0.94))
            }
        }
        .interactiveDismissDisabled()
    }
}
