// SPDX-License-Identifier: GPL-3.0-or-later
import SolarCore
import SwiftUI

enum Theme {
    static let sky = Color("Colors/Sky"), teal = Color("Colors/Teal"), navy = Color("Colors/Navy"), deep = Color("Colors/Deep"), card = Color("Colors/Card")
    static let ink = Color("Colors/Ink"), soft = Color("Colors/Soft"), amber = Color("Colors/Amber"), cyan = Color("Colors/Cyan"), ok = Color("Colors/Ok"), alert = Color("Colors/Alert")
}

enum Wallpaper: String, CaseIterable, Identifiable {
    case aegean, light, dark
    var id: String { rawValue }
    var name: String { switch self { case .aegean: "Aegean Sky"; case .light: "Light"; case .dark: "Dark" } }
    var asset: String { "Wallpaper" + rawValue.capitalized }
}

/// Wallpaper with a navy veil, so that text beside the cards stays readable.
struct Backdrop: View {
    @AppStorage("wallpaper") private var wallpaper = Wallpaper.aegean
    var body: some View {
        GeometryReader { g in
            Image(wallpaper.asset).resizable().scaledToFill().frame(width: g.size.width, height: g.size.height).clipped()
                .overlay(LinearGradient(colors: [Theme.sky.opacity(0.55), Theme.navy.opacity(0.82), Theme.deep.opacity(0.94)], startPoint: .top, endPoint: .bottom))
        }
        .ignoresSafeArea().accessibilityHidden(true)
    }
}

struct Card<Content: View>: View {
    let title: String, icon: String
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label { Text(title).foregroundStyle(Theme.ink) } icon: { Image(systemName: icon).foregroundStyle(Theme.amber) }
                .font(.headline).accessibilityAddTraits(.isHeader)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(16)
        .glassEffect(.regular.tint(Theme.card.opacity(0.72)), in: .rect(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(0.14)).allowsHitTesting(false))
    }
}

/// One scrolling page: a single column on iPhone, two on wide windows.
struct Page<Left: View, Right: View>: View {
    let title: String
    @ViewBuilder var left: Left
    @ViewBuilder var right: Right
    @State private var width: CGFloat = 0
    var body: some View {
        ScrollView {
            Group {
                if width >= 820 {
                    HStack(alignment: .top, spacing: 14) { VStack(spacing: 14) { left }.frame(maxWidth: .infinity); VStack(spacing: 14) { right }.frame(maxWidth: .infinity) }
                } else {
                    VStack(spacing: 14) { left; right }
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 24).frame(maxWidth: 1240).frame(maxWidth: .infinity)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .scrollDismissesKeyboard(.interactively)
        .background { Backdrop() }
        .navigationTitle(title)
        #if os(iOS)
        .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) } } }
        #endif
    }
}

struct Row: View {
    let name: String, value: String
    init(_ name: String, _ value: String) { self.name = name; self.value = value }
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) { Text(name).foregroundStyle(Theme.soft); Spacer(minLength: 12); Text(value).fontWeight(.semibold).monospacedDigit() }
            VStack(alignment: .leading, spacing: 2) { Text(name).foregroundStyle(Theme.soft); Text(value).fontWeight(.semibold) }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(Theme.ink).accessibilityElement(children: .combine)
    }
}

/// A menu with its name in front, because iOS hides the name outside forms.
struct Choice<T: Hashable, Options: View>: View {
    let name: String
    @Binding var selection: T
    @ViewBuilder let options: Options
    init(_ name: String, selection: Binding<T>, @ViewBuilder options: () -> Options) { self.name = name; _selection = selection; self.options = options() }
    var body: some View {
        HStack { Text(name).foregroundStyle(Theme.soft).accessibilityHidden(true); Spacer(minLength: 8); Picker(name, selection: $selection) { options }.labelsHidden().pickerStyle(.menu).layoutPriority(1) }.frame(minHeight: 34)
    }
}

struct Note: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.footnote).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading) }
}

/// Labelled number with a unit. Values outside the range move to the nearest limit.
struct NumberField: View {
    let label: String, unit: String, range: ClosedRange<Double>
    var digits = 2
    @Binding var value: Double
    @State private var text = ""
    @FocusState private var editing: Bool
    init(_ label: String, _ value: Binding<Double>, unit: String = "", in range: ClosedRange<Double>, digits: Int = 2) {
        self.label = label; _value = value; self.unit = unit; self.range = range; self.digits = digits
    }
    init(_ label: String, _ value: Binding<Int>, unit: String = "", in range: ClosedRange<Int>) {
        self.init(label, Binding(get: { Double(value.wrappedValue) }, set: { value.wrappedValue = Int($0.rounded()) }), unit: unit, in: Double(range.lowerBound)...Double(range.upperBound), digits: 0)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.footnote).foregroundStyle(Theme.soft).lineLimit(2, reservesSpace: false)
            HStack(spacing: 6) {
                TextField(label, text: $text).focused($editing)
                    .textFieldStyle(.plain).labelsHidden().monospacedDigit().accessibilityLabel(unit.isEmpty ? label : "\(label), \(unit)")
                #if os(iOS)
                    .keyboardType(range.lowerBound < 0 ? .numbersAndPunctuation : digits == 0 ? .numberPad : .decimalPad)
                #endif
                if !unit.isEmpty { Text(unit).font(.footnote).foregroundStyle(Theme.soft).accessibilityHidden(true) }
            }
            .padding(.horizontal, 12).frame(minHeight: 44).background(Theme.deep.opacity(0.6), in: .rect(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(0.14)).allowsHitTesting(false))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .onChange(of: value, initial: true) { if !editing { text = num(value, digits) } }
        .onChange(of: editing) { if !editing { text = num(value, digits) } }
        .onChange(of: text) { if editing, let v = typedNumber(text) { value = min(range.upperBound, max(range.lowerBound, v)) } }
    }
}

struct Fields<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View { LazyVGrid(columns: [GridItem(.adaptive(minimum: 136), spacing: 12, alignment: .bottom)], spacing: 12) { content } }
}

struct FindingRow: View {
    let finding: Finding
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: finding.level == .ok ? "checkmark.circle" : finding.level == .warning ? "exclamationmark.circle" : "exclamationmark.triangle.fill")
                .foregroundStyle(finding.level == .ok ? Theme.ok : finding.level == .warning ? Theme.amber : Theme.alert)
            VStack(alignment: .leading, spacing: 2) {
                Text(finding.title).fontWeight(.medium).foregroundStyle(Theme.ink)
                Text(finding.detail).font(.subheadline).foregroundStyle(Theme.soft)
                if !finding.reference.isEmpty { Text(finding.reference).font(.caption).foregroundStyle(Theme.cyan) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
        .accessibilityLabel("\(finding.title): \(finding.level == .ok ? "passes" : "needs work"). \(finding.detail) \(finding.reference)")
    }
}

/// Problems first, passed checks folded away.
struct FindingList: View {
    let findings: [Finding]
    @State private var open = false
    var body: some View {
        let bad = findings.filter { $0.level != .ok }.sorted { $0.level == .danger && $1.level != .danger }, good = findings.filter { $0.level == .ok }
        VStack(alignment: .leading, spacing: 12) {
            ForEach(bad) { FindingRow(finding: $0) }
            if !good.isEmpty {
                DisclosureGroup(isExpanded: $open) { VStack(spacing: 12) { ForEach(good) { FindingRow(finding: $0) } }.padding(.top, 8) } label: {
                    Label("\(good.count) checks pass", systemImage: "checkmark.circle").foregroundStyle(Theme.ok).fontWeight(.medium)
                }
            }
        }
    }
}

struct Verdict: View {
    let report: Report
    var body: some View {
        let n = report.problems
        Label(n == 0 ? "All sizing and protection checks pass" : "\(n) check\(n == 1 ? "" : "s") need\(n == 1 ? "s" : "") work", systemImage: n == 0 ? "checkmark.circle" : "exclamationmark.triangle")
            .fontWeight(.semibold).foregroundStyle(n == 0 ? Theme.ok : report.dangers > 0 ? Theme.alert : Theme.amber)
    }
}

func kWh(_ wh: Double) -> String { num(wh / 1000) + " kWh" }

/// The orange button. A Mac window in the background draws it dark, so its text turns light there.
private struct MainButton: ViewModifier {
    #if os(macOS)
    @Environment(\.appearsActive) private var active
    #else
    private let active = true
    #endif
    func body(content: Content) -> some View { content.buttonStyle(.glassProminent).foregroundStyle(active ? Theme.deep : Theme.ink) }
}
extension View { func mainButton() -> some View { modifier(MainButton()) } }
