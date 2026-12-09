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
/// A disk's treemap, after disktree's palette (MIT,
/// `crates/disktree-app/src/palette.rs`): a tile's hue is its kind of data,
/// every hue at the same muted saturation, and deeper tiles lift a little so
/// nesting reads without borders. Space that can go is a hatch, not a colour.
extension Palette {
  /// The hue of a kind, and how much colour it carries: documents and the
  /// rest carry almost none, and the system little, so they stay behind.
  private static func hue(_ category: DiskCategory) -> (Double, Double) {
    switch category {
    case .code: (0.605, 1)
    case .agentScratch: (0.065, 1)
    case .toolchain: (0.415, 1)
    case .synced: (0.535, 1)
    case .git: (0.955, 1)
    case .media: (0.745, 1)
    case .cache: (0.14, 0.95)
    case .apps: (0.86, 0.9)
    case .system: (0.62, 0.4)
    case .documents: (0.6, 0.18)
    case .other: (0.6, 0.08)
    }
  }
  /// Depths a fill tells apart; deeper ones take the last.
  static let diskDepths = 5
  private static let diskFills: [DiskCategory: [Color]] = Dictionary(
    uniqueKeysWithValues: DiskCategory.allCases.map { category in
      let (h, chroma) = hue(category)
      return (
        category,
        (0..<diskDepths).map { depth in
          let step = Double(depth)
          return Color(
            light: hsl(h, 0.30 * chroma, 0.84 - 0.03 * step, toward: 0xf7f8f4),
            dark: hsl(h, 0.26 * chroma, 0.215 + 0.028 * step, toward: 0x1b231f))
        }
      )
    })
  private static let diskAccents: [DiskCategory: Color] = Dictionary(
    uniqueKeysWithValues: DiskCategory.allCases.map { category in
      let (h, chroma) = hue(category)
      return (
        category,
        Color(light: hsl(h, 0.45 * chroma, 0.46), dark: hsl(h, 0.42 * chroma, 0.52))
      )
    })
  /// A tile of `category`, `depth` levels into the treemap.
  static func diskFill(_ category: DiskCategory, depth: Int) -> Color {
    diskFills[category]![min(depth, diskDepths - 1)]
  }
  /// The saturated hue of a kind: the strip over a first-level tile, and its
  /// swatch.
  static func diskAccent(_ category: DiskCategory) -> Color { diskAccents[category]! }
  /// The diagonal hatch over space that can go: quiet enough to leave the hue
  /// readable.
  static let diskHatch = Color(
    nsColor: NSColor(name: nil) { appearance in
      appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        ? NSColor.white.withAlphaComponent(0.16) : NSColor(hex: 0x1d2621).withAlphaComponent(0.18)
    })
  /// A colour from hue, saturation and lightness, pulled 12% toward `surface`
  /// so the treemap sits in the panel.
  private static func hsl(_ h: Double, _ s: Double, _ l: Double, toward surface: UInt32? = nil)
    -> UInt32
  {
    let c = (1 - abs(2 * l - 1)) * s
    let x = c * (1 - abs((h * 6).truncatingRemainder(dividingBy: 2) - 1))
    let m = l - c / 2
    let (r, g, b): (Double, Double, Double) =
      switch Int(h * 6) % 6 {
      case 0: (c, x, 0)
      case 1: (x, c, 0)
      case 2: (0, c, x)
      case 3: (0, x, c)
      case 4: (x, 0, c)
      default: (c, 0, x)
      }
    func channel(_ value: Double, _ shift: UInt32) -> UInt32 {
      var value = value + m
      if let surface { value += (Double(surface >> shift & 255) / 255 - value) * 0.12 }
      return UInt32((min(max(value, 0), 1) * 255).rounded()) << shift
    }
    return channel(r, 16) | channel(g, 8) | channel(b, 0)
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
