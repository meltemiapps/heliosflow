// SPDX-License-Identifier: GPL-3.0-or-later
import SolarCore
import SwiftUI

struct GuidesView: View {
    @AppStorage("wallpaper") private var wallpaper = Wallpaper.aegean
    private var version: String { "\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") ?? "") (\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") ?? ""))" }
    var body: some View {
        Page(title: "Build Guides") {
            Card(title: "Learn", icon: "book") {
                ForEach(Guide.all) { g in
                    NavigationLink { GuideView(guide: g) } label: {
                        HStack(spacing: 14) {
                            Image(systemName: g.icon).font(.title3).foregroundStyle(Theme.amber).frame(width: 30)
                            VStack(alignment: .leading, spacing: 2) { Text(g.title).fontWeight(.medium); Text(g.summary).font(.footnote).foregroundStyle(Theme.soft) }.multilineTextAlignment(.leading)
                            Spacer(minLength: 0); Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Theme.soft).accessibilityHidden(true)
                        }
                        .frame(minHeight: 44).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
        } right: {
            Card(title: "Wallpaper", icon: "photo") {
                HStack(spacing: 12) {
                    ForEach(Wallpaper.allCases) { w in
                        Button { wallpaper = w } label: {
                            VStack {
                                Image(w.asset).resizable().scaledToFill().frame(minWidth: 0, maxWidth: .infinity).frame(height: 110).clipShape(.rect(cornerRadius: 12))
                                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(wallpaper == w ? Theme.amber : .white.opacity(0.2), lineWidth: wallpaper == w ? 3 : 1))
                                Text(w.name).font(.footnote)
                            }
                        }
                        .buttonStyle(.plain).accessibilityAddTraits(wallpaper == w ? .isSelected : [])
                    }
                }
                ShareLink(item: Image(wallpaper.asset), preview: SharePreview("HeliosFlow \(wallpaper.name)", image: Image(wallpaper.asset))) { Label("Save or share this wallpaper", systemImage: "square.and.arrow.up") }.buttonStyle(.glass)
            }
            Card(title: "About HeliosFlow", icon: "info.circle") {
                Row("Version", version); Row("Licence", "GNU GPL, version 3 or later")
                Text("Free and open source. No advertising, no tracking and no data collection. Your designs stay on this device.").foregroundStyle(Theme.soft)
                HStack { NavigationLink("Read the licence") { LicenceView() }; Link("Source code", destination: URL(string: "https://github.com/meltemiapps/heliosflow")!) }.buttonStyle(.glass)
                Note("This program comes with no warranty. Sunshine and temperature data: NASA POWER. Country outlines: Natural Earth. Voltages and plugs: IEC World Plugs, through Wikipedia (CC BY-SA 4.0).")
            }
        }
        .foregroundStyle(Theme.ink)
    }
}

struct GuideView: View {
    let guide: Guide
    var body: some View {
        Page(title: guide.title) {
            Card(title: guide.summary, icon: guide.icon) { ForEach(guide.text, id: \.self) { Text($0).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true) } }
        } right: {
            Card(title: "Remember", icon: "checkmark.seal") { ForEach(guide.points, id: \.self) { p in Label { Text(p).foregroundStyle(Theme.ink) } icon: { Image(systemName: "checkmark").foregroundStyle(Theme.ok) } } }
        }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

struct LicenceView: View {
    @State private var text = ""
    var body: some View {
        ScrollView { Text(text).font(.caption.monospaced()).foregroundStyle(Theme.ink).textSelection(.enabled).padding() }
            .background { Backdrop() }.navigationTitle("Licence")
            .task { text = Bundle.main.url(forResource: "LICENSE", withExtension: nil).flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "https://www.gnu.org/licenses/gpl-3.0.html" }
    }
}
