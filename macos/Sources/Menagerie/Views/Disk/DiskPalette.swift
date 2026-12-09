import FleetKit
import SwiftUI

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
  static let diskHatch = Color(light: 0x1d2621, dark: 0xffffff).opacity(0.17)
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
