import MenagerieCore
import SwiftUI

/// One span of a trace: its name under its parent's, how long it took, and its
/// bar on the job's timeline. Work that took a large share of a long job has
/// its time in amber; that is where to look.
struct TraceRow: View {
  var row: TraceOutline.Row
  var expanded: Bool
  var start: Date
  var total: TimeInterval
  var now: Date
  var columns: TraceView.Columns
  /// A section of the activation, drawn in the summary's colour for it.
  var activation = false
  var toggle: () -> Void
  @State private var hovering = false
  static let height: CGFloat = 24
  var body: some View {
    HStack(spacing: 0) {
      HStack(spacing: 4) {
        if row.hasChildren {
          Button(action: toggle) {
            Image(systemName: "chevron.right").font(.caption2.bold())
              .rotationEffect(.degrees(expanded ? 90 : 0))
              .frame(width: 14, height: 14).contentShape(.rect)
          }
          .buttonStyle(.plain).foregroundStyle(Palette.muted)
          .accessibilityLabel(expanded ? "Collapse" : "Expand")
        } else {
          Color.clear.frame(width: 14, height: 14)
        }
        Text(span.name).lineLimit(1).truncationMode(.middle)
          .foregroundStyle(Palette.ink)
      }
      .padding(.leading, CGFloat(row.depth) * 16)
      .frame(width: columns.name, alignment: .leading)
      Text(durationText(seconds)).monospacedDigit()
        .foregroundStyle(hot ? Palette.amber : Palette.muted)
        .frame(width: columns.duration, alignment: .trailing)
        .padding(.trailing, columns.gap)
      TraceBar(
        span: span, start: start, total: total, now: now, width: columns.timeline,
        activation: activation
      )
      .frame(height: 10)
    }
    .font(.callout)
    .frame(height: Self.height)
    .background {
      Palette.ink.opacity(hovering ? Metrics.hoverOpacity : 0)
        .clipShape(.rect(cornerRadius: 6)).padding(.horizontal, -8)
    }
    .contentShape(.rect)
    .onHover { hovering = $0 }
    .onTapGesture(count: 2) { if row.hasChildren { toggle() } }
    .help(help)
    .accessibilityElement(children: .combine)
    .accessibilityLabel("\(span.name), \(durationText(seconds))")
    .accessibilityAddTraits(row.hasChildren ? .isButton : [])
    .accessibilityAction(named: expanded ? "Collapse" : "Expand") { toggle() }
  }
  private var span: Trace.Span { row.span }
  private var seconds: TimeInterval { span.duration(at: now) }
  private var hot: Bool { TraceOutline.isHot(row, total: total, now: now) }
  private var help: String {
    let share = total > 0 ? Int((seconds / total * 100).rounded()) : 0
    let at = durationText(span.start.timeIntervalSince(start))
    var lines = [span.name]
    if let detail = span.detail, detail != span.name { lines.append(detail) }
    lines.append(
      span.end == nil
        ? "Running for \(durationText(seconds)), from \(at) in"
        : "\(durationText(seconds)), \(share)% of the whole, from \(at) in")
    return lines.joined(separator: "\n")
  }
}
