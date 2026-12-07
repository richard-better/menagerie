import SwiftUI

/// The timeline's scale: a time at round intervals, a handful across.
struct TraceAxis: View {
  var total: TimeInterval
  var width: CGFloat
  var body: some View {
    ZStack(alignment: .topLeading) {
      ForEach(Self.ticks(total), id: \.self) { tick in
        Text(tick == 0 ? "0s" : durationText(tick)).font(.caption).monospacedDigit()
          .foregroundStyle(Palette.muted).fixedSize()
          .offset(x: x(tick))
      }
    }
    .frame(width: width, height: 16, alignment: .leading)
    .accessibilityHidden(true)
  }
  private func x(_ tick: TimeInterval) -> CGFloat {
    total > 0 ? width * tick / total : 0
  }
  /// Every multiple of the roundest step that gives at most five ticks, short
  /// of the end so the last label fits.
  nonisolated static func ticks(_ total: TimeInterval) -> [TimeInterval] {
    let steps: [TimeInterval] = [
      1, 2, 5, 10, 15, 30, 60, 120, 300, 600, 900, 1800, 3600, 7200,
    ]
    guard total > 0, let step = steps.first(where: { total / $0 <= 5 }) else { return [0] }
    return stride(from: 0, to: total * 0.92, by: step).map { $0 }
  }
}
