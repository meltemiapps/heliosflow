// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import Observation
import SolarCore
import SwiftData

@Model
final class SavedDesign {
    var name: String
    var updated: Date
    var json: Data
    init(name: String, updated: Date, json: Data) { self.name = name; self.updated = updated; self.json = json }
}

/// The open design, its results, and saving.
@MainActor @Observable
final class Studio {
    var design: SystemDesign {
        didSet { if design != oldValue { report = design.evaluate(); save() } }
    }
    private(set) var report: Report
    private(set) var current: SavedDesign
    @ObservationIgnored private let context: ModelContext
    var saveFailed = false
    /// True until the first design is chosen. Nothing is stored before that.
    private(set) var isNew = false

    init(context: ModelContext) {
        self.context = context
        var latest = FetchDescriptor<SavedDesign>(sortBy: [SortDescriptor(\.updated, order: .reverse)]); latest.fetchLimit = 1
        if let s = try? context.fetch(latest).first, let d = try? Export.design(from: s.json) {
            current = s; design = d; report = d.evaluate()
        } else {
            let d = SystemDesign.example
            current = SavedDesign(name: d.name, updated: .now, json: (try? Export.json(d)) ?? Data()); design = d; report = d.evaluate()
            // Only an empty store is a first launch. Tests skip the welcome unless they ask for it.
            let args = ProcessInfo.processInfo.arguments
            if (try? context.fetchCount(FetchDescriptor<SavedDesign>())) == 0, !args.contains("-uitest") || args.contains("-welcome") { isNew = true } else { context.insert(current); try? context.save() }
        }
    }
    /// Ends the welcome with the first design.
    func begin(_ d: SystemDesign) { isNew = false; add(d) }

    private func save() {
        guard !isNew, let data = try? Export.json(design) else { return }
        current.json = data; current.name = design.name; current.updated = .now
        do { try context.save(); saveFailed = false } catch { saveFailed = true }
    }
    func open(_ s: SavedDesign) throws {
        let d = try Export.design(from: s.json)
        current = s; s.updated = .now; design = d; report = d.evaluate(); try? context.save()
    }
    func add(_ d: SystemDesign) {
        let s = SavedDesign(name: d.name, updated: .now, json: (try? Export.json(d)) ?? Data())
        context.insert(s); current = s; design = d; report = d.evaluate(); try? context.save()
    }
    func delete(_ s: SavedDesign) {
        let wasOpen = s === current
        context.delete(s); try? context.save()
        guard wasOpen else { return }
        let rest = (try? context.fetch(FetchDescriptor<SavedDesign>(sortBy: [SortDescriptor(\.updated, order: .reverse)]))) ?? []
        for r in rest { if (try? open(r)) != nil { return } }
        add(.example)
    }
}
