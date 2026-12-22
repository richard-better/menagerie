import FleetKit
import SwiftUI

/// One span on the job's timeline, `width` across.
struct TraceBar: View {
  var span: Trace.Span
  var start: Date
  var total: TimeInterval
  var now: Date
  var width: CGFloat
  /// A section of the activation, drawn in the summary's colour for it.
  var activation = false
  var body: some View {
    let offset = total > 0 ? width * span.start.timeIntervalSince(start) / total : 0
    let length = total > 0 ? width * span.duration(at: now) / total : 0
    RoundedRectangle(cornerRadius: 3)
      .fill(activation ? TraceOutline.Part.activate.color : span.kind.color)
      .frame(width: max(2, min(length, width - offset)))
      .offset(x: min(max(0, offset), width - 2))
      .frame(width: width, alignment: .leading)
  }
}
