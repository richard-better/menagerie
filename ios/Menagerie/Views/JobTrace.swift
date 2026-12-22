import FleetKit
import SwiftUI

/// Where a job's time went, as on the Mac: the time each kind of work took,
/// then every step, section, build and download under what holds it. With no
/// width for columns, each has its bar on the job's timeline beneath its name.
struct JobTrace: View {
  var trace: Trace
  /// Spans opened or closed against `TraceOutline.opensAtFirst`.
  @State private var toggled: Set<Int> = []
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
    let activation = TraceOutline.activation(trace)
    let parts = TraceOutline.summary(trace, now: now)
    return GeometryReader { geometry in
      let width = max(80, geometry.size.width - 32)
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 0) {
          if parts.count > 1 {
            TraceSummary(parts: parts, total: total).padding(.bottom, 20)
          }
          TraceAxis(total: total, width: width)
          ForEach(TraceOutline.rows(trace, expanded: expanded)) { row in
            JobTraceRow(
              row: row, expanded: expanded(row.span), start: start, total: total, now: now,
              width: width, activation: activation.contains(row.id),
              toggle: { toggle(row.span) })
          }
          if trace.dropped > 0 {
            Text("\(trace.dropped) more spans were left out.").font(.footnote)
              .foregroundStyle(Palette.muted).padding(.top, 12)
          }
        }
        .padding(16)
      }
    }
  }
  private func expanded(_ span: Trace.Span) -> Bool {
    TraceOutline.opensAtFirst(span) != toggled.contains(span.id)
  }
  private func toggle(_ span: Trace.Span) {
    withAnimation(.snappy) {
      if toggled.contains(span.id) { toggled.remove(span.id) } else { toggled.insert(span.id) }
    }
  }
}
