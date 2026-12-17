import SwiftUI

/// The button owns the panel for as long as it remains in the view hierarchy.
struct MeshExitAnchor: NSViewRepresentable {
  @Binding var showing: Bool
  let mesh: MeshPreview
  let name: String
  let select: @MainActor (MeshPreview.Node, [String]) -> Void

  final class Coordinator {
    var panel: MeshExitWindow?
  }

  func makeCoordinator() -> Coordinator { Coordinator() }
  func makeNSView(context: Context) -> NSView { NSView() }

  func updateNSView(_ anchor: NSView, context: Context) {
    guard showing, let parent = anchor.window else {
      context.coordinator.panel?.dismiss()
      context.coordinator.panel = nil
      return
    }
    if let panel = context.coordinator.panel {
      panel.update(mesh: mesh, select: select)
      return
    }
    let panel = MeshExitWindow(mesh: mesh, name: name, anchor: anchor, select: select) {
      showing = false
    }
    context.coordinator.panel = panel
    panel.appearance = parent.effectiveAppearance
    parent.addChildWindow(panel, ordered: .above)
    panel.makeKeyAndOrderFront(nil)
  }

  static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
    coordinator.panel?.dismiss()
    coordinator.panel = nil
  }
}
