// SPDX-License-Identifier: GPL-3.0-or-later
import SolarCore
import SwiftData
import SwiftUI

@main
struct HeliosFlowApp: App {
    private let container: ModelContainer
    @State private var studio: Studio

    init() {
        let test = ProcessInfo.processInfo.arguments.contains("-uitest"), schema = Schema([SavedDesign.self])
        // Designs stay on this device: no iCloud database is attached.
        func make(_ memory: Bool) throws -> ModelContainer {
            try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: memory, cloudKitDatabase: .none))
        }
        do { container = try make(test) } catch {
            // An unreadable store must not stop the app from opening. The file is left as it is.
            container = try! make(true)
        }
        _studio = State(initialValue: Studio(context: container.mainContext))
    }

    var body: some Scene {
        // A fixed name: the default one comes from the view's type, so an update that changes the view could open without a window on the Mac.
        WindowGroup(id: "main") {
            Group { if studio.isNew { WelcomeView() } else { RootView() } }.environment(studio).modelContainer(container).preferredColorScheme(.dark).tint(Theme.amber)
            #if os(macOS)
                .frame(minWidth: 760, minHeight: 600)
            #endif
        }
        #if os(macOS)
        .defaultSize(width: 1200, height: 860).restorationBehavior(.disabled)
        #endif
    }
}
