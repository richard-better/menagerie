import FleetKit
import SwiftUI

/// One span of a job's trace: its name under its parent's and how long it took,
/// over its bar. Tapping one that holds others opens or closes it. Work that
/// took a large share of a long job has its time in amber.
struct JobTraceRow: View {
  var row: TraceOutline.Row
  var expanded: Bool
  var start: Date
  var total: TimeInterval
  var now: Date
  var width: CGFloat
  /// A section of the activation, drawn in the summary's colour for it.
  var activation: Bool
  var toggle: () -> Void
  var body: some View {
    let time = durationText(row.span.duration(at: now))
    Button(action: toggle) {
      VStack(alignment: .leading, spacing: 5) {
        HStack(spacing: 6) {
          Text(row.span.name).lineLimit(1).truncationMode(.middle).foregroundStyle(Palette.ink)
          if row.hasChildren {
            Image(systemName: "chevron.right").font(.caption2.bold())
              .rotationEffect(.degrees(expanded ? 90 : 0)).foregroundStyle(Palette.muted)
          }
          Spacer(minLength: 8)
          Text(time).monospacedDigit()
            .foregroundStyle(
              TraceOutline.isHot(row, total: total, now: now) ? Palette.amber : Palette.muted)
        }
        .font(.subheadline)
        .padding(.leading, CGFloat(row.depth) * 12)
        TraceBar(
          span: row.span, start: start, total: total, now: now, width: width,
          activation: activation
        )
        .frame(height: 6)
        .background(Palette.track.opacity(0.5), in: .rect(cornerRadius: 3))
      }
      .padding(.vertical, 7)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .allowsHitTesting(row.hasChildren)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(row.span.name), \(time)")
    .accessibilityAddTraits(row.hasChildren ? .isButton : [])
    .accessibilityHint(row.hasChildren ? (expanded ? "Collapses" : "Expands") : "")
  }
}
