import MenagerieCore
import SwiftUI

/// What the owner's own scripts say of the machine, a label and a value each,
/// in amber when one needs attention or has stopped being updated.
struct ReadingList: View {
  var lines: [CustomReadings.Line]
  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("Readings").font(Metrics.heading).padding(.bottom, 4)
      LazyVGrid(
        columns: [
          GridItem(.adaptive(minimum: 250, maximum: 320), spacing: 16, alignment: .leading)
        ],
        alignment: .leading, spacing: 2
      ) {
        ForEach(lines) { line in
          HStack(spacing: 10) {
            Text(line.label).foregroundStyle(Palette.ink)
            Spacer(minLength: 8)
            Text(line.value).monospacedDigit()
              .foregroundStyle(line.needsAttention ? Palette.amber : Palette.muted)
          }
          .font(.callout).lineLimit(1).truncationMode(.tail)
          .padding(.horizontal, 8).padding(.vertical, 6)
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
