import MenagerieCore
import SwiftUI

/// Where a job's time went, as a waterfall: the time each kind of work took at
/// the top, then every step, section, build and download on one timeline,
/// each under what holds it. A running job's spans grow as it runs.
struct TraceView: View {
  var trace: Trace
  /// Spans opened or closed against `TraceOutline.opensAtFirst`.
  @State private var toggled: Set<Int> = []
  struct Columns {
    var name: CGFloat
    var duration: CGFloat = 64
    var gap: CGFloat = 12
    var timeline: CGFloat
  }
  var body: some View {
    if trace.spans.isEmpty {
      Text(trace.end == nil ? "Starting…" : "This job left no trace.")
        .foregroundStyle(Palette.muted)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else if let end = trace.end {
      content(now: end)
    } else {
      TimelineView(.periodic(from: .now, by: 1)) { context in content(now: context.date) }
    }
  }
  private func content(now: Date) -> some View {
    let start = trace.start ?? now
    let total = trace.duration(at: now)
    let rows = TraceOutline.rows(trace, expanded: expanded)
    let activation = TraceOutline.activation(trace)
    return GeometryReader { geometry in
      let columns = columns(width: geometry.size.width - 2 * Metrics.panelPadding)
      VStack(alignment: .leading, spacing: 16) {
        let parts = TraceOutline.summary(trace, now: now)
        if parts.count > 1 { TraceSummary(parts: parts, total: total) }
        VStack(alignment: .leading, spacing: 4) {
          HStack(spacing: 0) {
            Spacer().frame(width: columns.name + columns.duration + columns.gap)
            TraceAxis(total: total, width: columns.timeline)
          }
          ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
              ForEach(rows) { row in
                TraceRow(
                  row: row, expanded: expanded(row.span), start: start, total: total, now: now,
                  columns: columns, activation: activation.contains(row.id),
                  toggle: { toggle(row.span) })
              }
            }
            .background(alignment: .topLeading) { grid(total: total, columns: columns) }
            .padding(.bottom, Metrics.panelPadding)
          }
          .scrollIndicators(.automatic)
        }
        if trace.dropped > 0 {
          Text("\(trace.dropped) more spans were left out.").font(.callout)
            .foregroundStyle(Palette.muted)
        }
      }
      .padding([.horizontal, .top], Metrics.panelPadding)
    }
    .background(Palette.panel)
  }
  /// The name takes up to two fifths of the width; the timeline the rest.
  private func columns(width: CGFloat) -> Columns {
    var columns = Columns(name: min(380, max(180, width * 0.4)), timeline: 0)
    columns.timeline = max(80, width - columns.name - columns.duration - columns.gap)
    return columns
  }
  /// Faint lines down the timeline at each tick.
  private func grid(total: TimeInterval, columns: Columns) -> some View {
    Canvas { context, size in
      guard total > 0 else { return }
      let left = columns.name + columns.duration + columns.gap
      for tick in TraceAxis.ticks(total) {
        let x = left + columns.timeline * tick / total
        context.fill(
          Path(CGRect(x: x, y: 0, width: 1, height: size.height)),
          with: .color(Palette.track))
      }
    }
    .accessibilityHidden(true)
  }
  private func expanded(_ span: Trace.Span) -> Bool {
    TraceOutline.opensAtFirst(span) != toggled.contains(span.id)
  }
  private func toggle(_ span: Trace.Span) {
    if toggled.contains(span.id) { toggled.remove(span.id) } else { toggled.insert(span.id) }
  }
}
