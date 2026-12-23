import MenagerieCore
import SwiftUI

/// What the owner's own scripts say of the machine, a label and a value each,
/// in amber when one needs attention or has stopped being updated.
struct ReadingList: View {
  var lines: [CustomReadings.Line]
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Readings").font(Metrics.heading)
      LazyVGrid(
        columns: Metrics.valueColumns, alignment: .leading, spacing: 14
      ) {
        ForEach(lines) { line in
          MachineValue(label: line.label) {
            // What is wrong comes first, and then what it said before that.
            if let detail = line.detail {
              Text(detail).foregroundStyle(Palette.amber).lineLimit(2)
              Text(line.value).font(.callout).monospacedDigit().foregroundStyle(Palette.muted)
            } else {
              Text(line.value).monospacedDigit()
                .foregroundStyle(line.needsAttention ? Palette.amber : Palette.ink)
            }
          }
          .help([line.value, line.detail].compactMap(\.self).joined(separator: "\n"))
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(line.label)
          .accessibilityValue(
            [line.value, line.detail, line.needsAttention ? "Needs attention" : nil]
              .compactMap(\.self).joined(separator: ", "))
        }
      }
    }
  }
}
