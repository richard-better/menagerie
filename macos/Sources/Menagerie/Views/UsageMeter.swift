import MenagerieCore
import SwiftUI

struct UsageMeter: View {
  var name: String
  var usage: Usage?
  var body: some View {
    VStack(alignment: .leading) {
      HStack {
        Text(name)
        Spacer()
        Text(
          usage.map {
            String(
              format: "%.1f / %.1f GB", Double($0.usedBytes) / 1e9, Double($0.totalBytes) / 1e9)
          } ?? "Unavailable"
        ).font(.caption).monospacedDigit()
      }
      Dots(
        fraction: usage?.fraction ?? 0,
        color: (usage?.fraction ?? 0) > 0.95
          ? .red : (usage?.fraction ?? 0) > 0.85 ? Palette.amber : Palette.ink)
    }.frame(maxWidth: .infinity)
  }
}
