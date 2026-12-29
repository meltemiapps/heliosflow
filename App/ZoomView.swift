// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

/// The circuit in a card. A tap opens it on the whole screen, except where taps already switch parts on and off.
struct Diagram: View {
    let circuit: CircuitView
    @Binding var enlarged: Bool
    var body: some View {
        circuit.frame(maxWidth: 560).frame(maxWidth: .infinity)
            .contentShape(.rect)
            .gesture(TapGesture().onEnded { enlarged = true }, isEnabled: circuit.onTap == nil)
        #if os(iOS)
            .fullScreenCover(isPresented: $enlarged) { ZoomView(circuit: circuit) }
        #else
            .sheet(isPresented: $enlarged) { ZoomView(circuit: circuit).frame(minWidth: 700, idealWidth: 900, minHeight: 640, idealHeight: 820) }
        #endif
    }
}

/// Pinch, drag or use the buttons to look closer. The picture is redrawn at each size, so it stays sharp.
struct ZoomView: View {
    let circuit: CircuitView
    @Environment(\.dismiss) private var dismiss
    @State private var zoom = 1.0
    @State private var offset = CGSize.zero
    private let limit = 1.0...5.0

    var body: some View {
        NavigationStack {
            GeometryReader { g in
                let fit = min(g.size.width / circuit.ratio, g.size.height), base = CGSize(width: fit * circuit.ratio, height: fit)
                big.frame(width: base.width * zoom, height: base.height * zoom)
                    .offset(offset).frame(width: g.size.width, height: g.size.height).contentShape(.rect).clipped()
                    .modifier(PinchAndPan { move, k, p in
                        offset = clamp(CGSize(width: offset.width + move.width, height: offset.height + move.height), zoom, base, g.size)
                        if k != 1 { set(zoom * k, at: CGPoint(x: p.x - g.size.width / 2, y: p.y - g.size.height / 2), base, g.size) }
                    })
                    .accessibilityElement(children: .contain).accessibilityIdentifier("zoom-area")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } }
                        ToolbarItemGroup(placement: .primaryAction) {
                            Button("Zoom out", systemImage: "minus.magnifyingglass") { step(1 / 1.5, base, g.size) }.disabled(zoom <= limit.lowerBound)
                            Button("Zoom in", systemImage: "plus.magnifyingglass") { step(1.5, base, g.size) }.disabled(zoom >= limit.upperBound)
                        }
                    }
                    .onChange(of: g.size) { zoom = 1; offset = .zero }
            }
            .padding(8).background(Theme.navy)
            #if os(iOS)
            .toolbarBackground(.hidden, for: .navigationBar)
            #endif
        }
        .preferredColorScheme(.dark)
    }

    private var big: CircuitView { var c = circuit; c.textScale = 1.3; return c }
    private func step(_ k: Double, _ base: CGSize, _ view: CGSize) { withAnimation(.snappy) { set(zoom * k, at: .zero, base, view) } }
    /// Keeps the point under the fingers in place.
    private func set(_ wanted: Double, at p: CGPoint, _ base: CGSize, _ view: CGSize) {
        let new = min(limit.upperBound, max(limit.lowerBound, wanted)), k = new / zoom; zoom = new
        offset = clamp(CGSize(width: p.x - (p.x - offset.width) * k, height: p.y - (p.y - offset.height) * k), zoom, base, view)
    }
    private func clamp(_ o: CGSize, _ zoom: Double, _ base: CGSize, _ view: CGSize) -> CGSize {
        let x = max(0, (base.width * zoom - view.width) / 2), y = max(0, (base.height * zoom - view.height) / 2)
        return CGSize(width: min(x, max(-x, o.width)), height: min(y, max(-y, o.height)))
    }
}

/// Reports each small move, change of scale and the point between the fingers.
private struct PinchAndPan: ViewModifier {
    let change: (CGSize, Double, CGPoint) -> Void
    #if os(iOS)
    // SwiftUI's own drag takes both fingers of a pinch, so UIKit's recognisers are used, which can run together.
    func body(content: Content) -> some View {
        content.gesture(Pan { change($0, 1, .zero) }).gesture(Pinch { change(.zero, $0, $1) })
    }
    private final class Together: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(_ a: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith b: UIGestureRecognizer) -> Bool { a.view === b.view && (b is UIPinchGestureRecognizer || b is UIPanGestureRecognizer) }
    }
    private struct Pan: UIGestureRecognizerRepresentable {
        let moved: (CGSize) -> Void
        func makeCoordinator(converter: CoordinateSpaceConverter) -> Together { Together() }
        func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer { let r = UIPanGestureRecognizer(); r.maximumNumberOfTouches = 2; r.delegate = context.coordinator; return r }
        func handleUIGestureRecognizerAction(_ r: UIPanGestureRecognizer, context: Context) {
            let t = r.translation(in: r.view); r.setTranslation(.zero, in: r.view); moved(CGSize(width: t.x, height: t.y))
        }
    }
    private struct Pinch: UIGestureRecognizerRepresentable {
        let scaled: (Double, CGPoint) -> Void
        func makeCoordinator(converter: CoordinateSpaceConverter) -> Together { Together() }
        func makeUIGestureRecognizer(context: Context) -> UIPinchGestureRecognizer { let r = UIPinchGestureRecognizer(); r.delegate = context.coordinator; return r }
        func handleUIGestureRecognizerAction(_ r: UIPinchGestureRecognizer, context: Context) {
            guard r.state == .changed || r.state == .began else { return }
            scaled(r.scale, context.converter.localLocation); r.scale = 1
        }
    }
    #else
    @State private var dragged = CGSize.zero
    @State private var scale = 1.0
    func body(content: Content) -> some View {
        content
            .highPriorityGesture(DragGesture(minimumDistance: 8).onChanged { v in
                change(CGSize(width: v.translation.width - dragged.width, height: v.translation.height - dragged.height), 1, .zero); dragged = v.translation
            }.onEnded { _ in dragged = .zero })
            .simultaneousGesture(MagnifyGesture().onChanged { v in change(.zero, v.magnification / scale, v.startLocation); scale = v.magnification }.onEnded { _ in scale = 1 })
    }
    #endif
}
