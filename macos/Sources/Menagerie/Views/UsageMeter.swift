import SwiftUI

/// A named dot meter with its value on the right, read by VoiceOver as one
/// element, such as "Memory, 3.7 GB of 16 GB, 23 percent".
struct UsageMeter: View {
  var name: String
  var value: String
  var fraction: Double?
  var color: Color = Palette.ink
  var opensDetail = false
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(alignment: .firstTextBaseline) {
        Text(name)
        if opensDetail { Image(systemName: "chevron.right").font(.caption2) }
        Spacer()
        Text(value).monospacedDigit().foregroundStyle(Palette.muted)
      }
      Dots(fraction: fraction ?? 0, color: color)
    }
    .frame(maxWidth: .infinity)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(name)
    .accessibilityValue(
      [value, fraction.map { $0.formatted(.percent.precision(.fractionLength(0))) }]
        .compactMap { $0 }.joined(separator: ", "))
  }
}
