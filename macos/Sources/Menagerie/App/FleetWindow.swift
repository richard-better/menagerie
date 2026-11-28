import AppKit

/// The single fleet window, found by the identifier SwiftUI gives its scene.
@MainActor enum FleetWindow {
  static let id = "fleet"
  static var current: NSWindow? { NSApp?.windows.first { $0.identifier?.rawValue == id } }
  static var isVisible: Bool { current?.isVisible == true }
  /// Wide enough for the sidebar, the detail at full width and the history.
  static let widthWithHistory: CGFloat = 1360
  /// The width the window gained for the history, and the width it then had.
  private static var widened: (by: CGFloat, to: CGFloat)?
  /// Widens the window when the history opens, so the detail keeps its width
  /// and the sidebar stays open, and gives the width back once it closes, as
  /// Xcode does with its inspector.
  static func makeRoom(forHistory shown: Bool) {
    guard let window = current, let visible = window.screen?.visibleFrame else { return }
    if shown {
      let grow = min(widthWithHistory - window.frame.width, visible.width - window.frame.width)
      guard grow > 0 else { return }
      var frame = window.frame
      frame.size.width += grow
      frame.origin.x = max(visible.minX, min(frame.origin.x, visible.maxX - frame.width))
      widened = (grow, frame.width)
      window.setFrame(frame, display: true, animate: true)
    } else if let widened {
      self.widened = nil
      guard window.frame.width == widened.to else { return }
      // After the history has closed, so the detail never narrows meanwhile.
      Task { @MainActor in
        try? await Task.sleep(for: .milliseconds(300))
        var frame = window.frame
        frame.size.width -= widened.by
        window.setFrame(frame, display: true, animate: true)
      }
    }
  }
}
