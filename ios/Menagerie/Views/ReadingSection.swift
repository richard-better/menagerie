import FleetKit
import SwiftUI

/// What the owner's own scripts say of the machine. One that needs attention is
/// amber, and one no longer updated says so, with no tooltip to say it.
struct ReadingSection: View {
  var lines: [CustomReadings.Line]
  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("Readings").font(.title3.weight(.semibold)).padding(.bottom, 6)
      ForEach(lines) { line in
        VStack(alignment: .leading, spacing: 1) {
          HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(line.label).foregroundStyle(Palette.ink)
            Spacer(minLength: 8)
            Text(line.value).monospacedDigit().multilineTextAlignment(.trailing)
              .foregroundStyle(line.needsAttention ? Palette.amber : Palette.muted)
          }
          if let detail = line.detail {
            Text(detail).font(.footnote).foregroundStyle(Palette.amber)
          }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
        .accessibilityHint(line.needsAttention ? "Needs attention" : "")
      }
    }
    .card()
  }
}
