import AppKit
import SwiftUI

extension NSColor {
  convenience init(hex: UInt32) {
    self.init(
      srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
      blue: CGFloat(hex & 255) / 255, alpha: 1)
  }
}
extension Color {
  /// A colour that follows the appearance it is drawn in.
  init(light: UInt32, dark: UInt32) {
    self.init(
      nsColor: NSColor(name: nil) { appearance in
        NSColor(hex: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
      })
  }
}
/// Colour carries meaning: green is healthy or charging, amber needs attention,
/// sage is the primary action. Every colour has a light and a dark variant.
enum Palette {
  /// The window behind the machine strip and the status line.
  static let background = Color(light: 0xe9ece6, dark: 0x151c19)
  /// The panel the selected machine's details sit on.
  static let panel = Color(light: 0xf7f8f4, dark: 0x1b231f)
  /// Service tiles and other raised surfaces.
  static let raised = Color(light: 0xdfe4dc, dark: 0x232d28)
  static let ink = Color(light: 0x1d2621, dark: 0xf0eee8)
  static let muted = Color(light: 0x5c6862, dark: 0x939e97)
  /// Unlit dots in meters and charts.
  static let track = Color(light: 0xd3d9d1, dark: 0x2f3b35)
  /// Sage for text and links.
  static let accent = Color(light: 0x3f6b48, dark: 0xc5dcc0)
  /// Sage for controls: prominent buttons, selected segments, checkboxes.
  static let tint = Color(light: 0x3f6b48, dark: 0x5b8964)
  static let amber = Color(light: 0x94600f, dark: 0xd9a657)
  static let green = Color(light: 0x2b7a43, dark: 0x7ccb93)
  static let red = Color(light: 0xb3261e, dark: 0xf2867c)
}
/// Shared spacing and sizes, so every surface keeps the same rhythm.
enum Metrics {
  static let panelPadding: CGFloat = 24
  static let sectionSpacing: CGFloat = 20
  static let rowPadding: CGFloat = 12
  static let cornerRadius: CGFloat = 8
  /// Detail content stops growing here, so values stay near their labels.
  static let readableWidth: CGFloat = 900
  static let serviceTile: CGFloat = 24
  static let serviceGlyph: CGFloat = 14
  static let hoverOpacity = 0.06
}
