import SwiftUI

extension Color {
  init(hex: UInt32) {
    self.init(
      .sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255,
      blue: Double(hex & 255) / 255, opacity: 1)
  }
}
enum Palette {
  static let background = Color(hex: 0x151c19), panel = Color(hex: 0x1b231f),
    raised = Color(hex: 0x232d28),
    ink = Color(hex: 0xf0eee8), muted = Color(hex: 0x939e97), accent = Color(hex: 0xc5dcc0),
    amber = Color(hex: 0xd9a657), green = Color(hex: 0x7ccb93)
}
