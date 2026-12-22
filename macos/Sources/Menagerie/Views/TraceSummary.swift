import FleetKit
import SwiftUI

/// The whole job at a glance: one bar split by the kind of work, the time each
/// took beneath it, and the total.
struct TraceSummary: View {
  var parts: [(part: TraceOutline.Part, seconds: TimeInterval)]
  var total: TimeInterval
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      GeometryReader { geometry in
        HStack(spacing: 2) {
          ForEach(parts, id: \.part) { part in
            part.part.color
              .frame(width: max(2, width(part.seconds, in: geometry.size.width)))
          }
        }
        .clipShape(.capsule)
      }
      .frame(height: 8)
      .accessibilityHidden(true)
      #if os(macOS)
        HStack(spacing: 16) {
          legend
          Spacer(minLength: 0)
          whole
        }
        .font(.callout)
      #else
        FlowLayout(spacing: 16) {
          legend
          whole
        }
        .font(.footnote)
      #endif
    }
  }
  private var legend: some View {
    ForEach(parts, id: \.part) { part in
      HStack(spacing: 6) {
        Circle().fill(part.part.color).frame(width: 8, height: 8)
        Text(part.part.rawValue).foregroundStyle(Palette.muted)
        Text(durationText(part.seconds)).monospacedDigit()
      }
      .accessibilityElement(children: .combine)
    }
  }
  private var whole: some View {
    Text(durationText(total)).monospacedDigit().fontWeight(.semibold)
      .accessibilityLabel("\(durationText(total)) in all")
  }
  /// The parts share the width less the gaps between them.
  private func width(_ seconds: TimeInterval, in width: CGFloat) -> CGFloat {
    let sum = parts.map(\.seconds).reduce(0, +)
    guard sum > 0 else { return 0 }
    return (width - CGFloat(parts.count - 1) * 2) * seconds / sum
  }
}
