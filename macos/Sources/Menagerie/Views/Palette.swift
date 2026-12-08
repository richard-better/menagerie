import AppKit
import MenagerieCore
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
  /// The window behind the machine strip, from the title bar down.
  static let background = Color(light: 0xe9ece6, dark: 0x151c19)
  /// The detail pane the selected machine sits on.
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
  /// Commit graph lines, one colour per branch line, cycling. Amber is left out:
  /// it marks commits the selected machine is missing.
  static let graphLines = [
    Color(light: 0x3f6b48, dark: 0x8fbf97), Color(light: 0x2f5f99, dark: 0x82aee3),
    Color(light: 0x6a4a99, dark: 0xb79be0), Color(light: 0x2a7a75, dark: 0x76c7c0),
    Color(light: 0x9a3f57, dark: 0xe293a8), Color(light: 0x6b5d3a, dark: 0xc4b48c),
  ]
}
extension Palette {
  /// A kind of data in a disk's treemap, as its colour, in hues apart from the
  /// amber of attention and the green of health.
  static func disk(_ category: DiskCategory) -> Color {
    switch category {
    case .code: Color(light: 0x2f6fbf, dark: 0x6fa8f0)
    case .agentScratch: Color(light: 0xc4553a, dark: 0xf28f72)
    case .toolchain: Color(light: 0x1f8a80, dark: 0x5fd0c4)
    case .synced: Color(light: 0x1f86b0, dark: 0x6cc9ef)
    case .git: Color(light: 0xb03a63, dark: 0xef8aab)
    case .media: Color(light: 0x7b4fc0, dark: 0xb999f0)
    case .documents: Color(light: 0x7a6a2e, dark: 0xcdb977)
    case .cache: Color(light: 0x9a6a4a, dark: 0xd8a47e)
    case .apps: Color(light: 0x9c3f9c, dark: 0xdc8ad8)
    case .system: Color(light: 0x4f6a96, dark: 0x96acd6)
    case .other: muted
    }
  }
}
/// Shared spacing and sizes, so every surface keeps the same rhythm.
enum Metrics {
  static let panelPadding: CGFloat = 24
  static let sectionSpacing: CGFloat = 20
  static let rowPadding: CGFloat = 12
  static let cornerRadius: CGFloat = 8
  static let serviceTile: CGFloat = 24
  static let serviceGlyph: CGFloat = 14
  static let hoverOpacity = 0.06
  /// Section headings in the detail, such as Load and Services.
  static let heading: Font = .title3.weight(.semibold)
}
