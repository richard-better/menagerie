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
      bar.frame(width: columns.timeline, height: 10, alignment: .leading)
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
  /// Work, not a step or section that only holds it, taking a fifth or more
  /// of a job long enough for that to matter.
  private var hot: Bool {
    let holds = row.hasChildren && [.step, .section, .realisation].contains(span.kind)
    return !holds && span.kind != .phase && total >= 10 && seconds >= total * 0.2
  }
  private var bar: some View {
    let width = columns.timeline
    let offset = total > 0 ? width * span.start.timeIntervalSince(start) / total : 0
    let length = total > 0 ? width * seconds / total : 0
    return RoundedRectangle(cornerRadius: 3)
      .fill(activation ? TraceOutline.Part.activate.color : span.kind.color)
      .frame(width: max(2, min(length, width - offset)), height: 10)
      .offset(x: min(max(0, offset), width - 2))
  }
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
