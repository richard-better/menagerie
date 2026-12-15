import SwiftUI
import UIKit

extension UIColor {
  convenience init(hex: UInt32) {
    self.init(
      red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
      blue: CGFloat(hex & 255) / 255, alpha: 1)
  }
}
extension Color {
  /// A colour that follows the appearance it is drawn in.
  init(light: UInt32, dark: UInt32) {
    self.init(
      uiColor: UIColor { traits in
        UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
      })
  }
}
/// The Mac app's palette (`macos/Sources/Menagerie/Views/Palette.swift`), with
/// the same meanings: green is healthy, amber needs attention, sage is the
/// primary action. Keep the two in step.
enum Palette {
  static let selection = Color(light: 0xd1dfce, dark: 0x324b3a)
  static let background = Color(light: 0xe9ece6, dark: 0x151c19)
  /// Cards and the detail's sections.
  static let panel = Color(light: 0xf7f8f4, dark: 0x1b231f)
  /// Service tiles and other raised surfaces.
  static let raised = Color(light: 0xdfe4dc, dark: 0x232d28)
  static let ink = Color(light: 0x1d2621, dark: 0xf0eee8)
  static let muted = Color(light: 0x5c6862, dark: 0x939e97)
  /// Unlit dots in meters and charts.
  static let track = Color(light: 0xd3d9d1, dark: 0x2f3b35)
  static let accent = Color(light: 0x3f6b48, dark: 0xc5dcc0)
  static let tint = Color(light: 0x3f6b48, dark: 0x5b8964)
  static let amber = Color(light: 0x94600f, dark: 0xd9a657)
  static let green = Color(light: 0x2b7a43, dark: 0x7ccb93)
  static let red = Color(light: 0xb3261e, dark: 0xf2867c)
  /// Commit graph lines, one colour per branch line, cycling. Amber is left out:
  /// it marks commits the machine is missing.
  static let graphLines = [
    Color(light: 0x3f6b48, dark: 0x8fbf97), Color(light: 0x2f5f99, dark: 0x82aee3),
    Color(light: 0x6a4a99, dark: 0xb79be0), Color(light: 0x2a7a75, dark: 0x76c7c0),
    Color(light: 0x9a3f57, dark: 0xe293a8), Color(light: 0x6b5d3a, dark: 0xc4b48c),
  ]
}
