import AppKit
import SwiftUI

/// Removes the line and shadow AppKit draws where the sidebar meets the
/// detail, so the column's colour runs into the panel's notch. SwiftUI offers
/// no setting for either, so the enclosing split view's own divider and
/// shadow views are kept hidden, again whenever AppKit shows them.
struct SeamlessSplit: NSViewRepresentable {
  let width: CGFloat
  func makeNSView(context: Context) -> Probe { Probe() }
  func updateNSView(_ nsView: Probe, context: Context) {
    nsView.sidebarWidth = width
    nsView.hideSeams()
  }

  final class Probe: NSView {
    var sidebarWidth: CGFloat = 0
    private static let seams: Set<String> = ["NSSplitDividerView", "_NSSplitViewShadowView"]
    private var observations: [ObjectIdentifier: NSKeyValueObservation] = [:]
    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      hideSeams()
    }
    override func layout() {
      super.layout()
      hideSeams()
    }
    func hideSeams() {
      guard
        let split = sequence(first: superview, next: { $0?.superview }).lazy
          .compactMap({ $0 as? NSSplitView }).first
      else { return }
      // AppKit restores the same saved divider position for both fleet layouts.
      if let sidebar = split.arrangedSubviews.first, sidebarWidth > 0,
        sidebar.frame.width > 0, abs(sidebar.frame.width - sidebarWidth) > 1,
        !split.isSubviewCollapsed(sidebar)
      {
        let width = sidebarWidth
        sidebarWidth = 0
        split.setPosition(width, ofDividerAt: 0)
      }
      for view in split.subviews where Self.seams.contains(NSStringFromClass(type(of: view))) {
        view.isHidden = true
        observations[ObjectIdentifier(view)] =
          observations[ObjectIdentifier(view)]
          ?? view.observe(\.isHidden) { view, _ in
            MainActor.assumeIsolated { if !view.isHidden { view.isHidden = true } }
          }
      }
    }
  }
}
