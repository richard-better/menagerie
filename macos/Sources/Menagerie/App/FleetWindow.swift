import AppKit

/// The single fleet window, found by the identifier SwiftUI gives its scene.
@MainActor enum FleetWindow {
  static let id = "fleet"
  static var current: NSWindow? { NSApp?.windows.first { $0.identifier?.rawValue == id } }
  /// Whether it has opened before, so that a Mac with no fleet file is shown it
  /// at the first launch and not at every login.
  static var wasOpened: Bool {
    get { UserDefaults.standard.bool(forKey: "fleetWindowOpened") }
    set { UserDefaults.standard.set(newValue, forKey: "fleetWindowOpened") }
  }
  static var isVisible: Bool { current?.isVisible == true }
}
