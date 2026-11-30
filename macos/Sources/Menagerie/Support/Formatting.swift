import SwiftUI

/// Ink while there is room, amber when filling up, red when nearly full.
func usageColor(_ fraction: Double) -> Color {
  fraction > 0.95 ? Palette.red : fraction > 0.85 ? Palette.amber : Palette.ink
}
