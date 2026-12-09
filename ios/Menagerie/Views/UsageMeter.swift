import SwiftUI

/// A named dot meter with its value under the name, read by VoiceOver as one
/// element, such as "Memory, 12 GB of 32 GB, 37 percent".
struct UsageMeter: View {
  var name: String
  var value: String
  var fraction: Double?
  var color: Color = Palette.ink
  /// Tapping it opens more, which a chevron beside the name says.
  var opens = false
  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(spacing: 4) {
        Text(name).font(.subheadline.weight(.medium))
        if opens {
          Image(systemName: "chevron.right").font(.caption2.weight(.semibold))
            .foregroundStyle(Palette.muted)
        }
      }
      Text(value).font(.footnote).monospacedDigit().foregroundStyle(Palette.muted)
        .lineLimit(1).minimumScaleFactor(0.8)
      DotMeter(fraction: fraction ?? 0, color: color)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(name)
    .accessibilityValue(
      [value, fraction.map { $0.formatted(.percent.precision(.fractionLength(0))) }]
        .compactMap { $0 }.joined(separator: ", "))
  }
}
