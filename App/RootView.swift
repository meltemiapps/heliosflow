// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

enum Section: String, CaseIterable { case studio, calculator, sun, home, guides }

struct RootView: View {
    @State private var tab: Section = {
        let a = ProcessInfo.processInfo.arguments
        return a.firstIndex(of: "-tab").flatMap { a.indices.contains($0 + 1) ? Section(rawValue: a[$0 + 1]) : nil } ?? .studio
    }()
    #if os(macOS)
    private let studioTitle = "Studio" // The Mac sidebar is too narrow for the full name.
    #else
    private let studioTitle = "Circuit Studio"
    #endif
    var body: some View {
        TabView(selection: $tab) {
            Tab(studioTitle, systemImage: "point.topleft.down.to.point.bottomright.curvepath", value: Section.studio) { NavigationStack { StudioView(tab: $tab) } }
            Tab("Calculator", systemImage: "plus.forwardslash.minus", value: Section.calculator) { NavigationStack { CalculatorView() } }
            Tab("GPS & Sun", systemImage: "location", value: Section.sun) { NavigationStack { SunView() } }
            Tab("Smart Home", systemImage: "house", value: Section.home) { NavigationStack { SmartHomeView() } }
            Tab("Build Guides", systemImage: "book", value: Section.guides) { NavigationStack { GuidesView() } }
        }
        .tabViewStyle(.sidebarAdaptable)
    }
}
