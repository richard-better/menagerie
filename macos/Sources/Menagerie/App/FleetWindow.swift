import AppKit

/// The single fleet window, found by the identifier SwiftUI gives its scene.
@MainActor enum FleetWindow {
  static let id = "fleet"
  static var current: NSWindow? { NSApp?.windows.first { $0.identifier?.rawValue == id } }
  static var isVisible: Bool { current?.isVisible == true }
}
