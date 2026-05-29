// VisualEffect — SwiftUI bridge to NSVisualEffectView. Step M brings native
// macOS vibrancy (the same translucent material Finder, Spotlight and Raycast
// use) to every JSON Vault surface so warm-dark surfaces blend with whatever
// is behind the window.
import SwiftUI
import AppKit

struct VisualEffect: NSViewRepresentable {
    var material: NSVisualEffectView.Material
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow
    var emphasized: Bool = false

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        view.isEmphasized = emphasized
        view.autoresizingMask = [.width, .height]
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.isEmphasized = emphasized
    }
}
