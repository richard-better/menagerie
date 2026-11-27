import MenagerieCore
import SwiftUI

struct LoadChart: View {
  var samples: [AgentStatus.Sample]
  var now: Int64
  var hours: Int
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(String(format: "peak %.2f", peak)).font(.caption).foregroundStyle(Palette.muted)
      DotDrawing(content: .history(samples.map { .init(at: $0.at, value: $0.value) }, now, hours))
        .frame(maxWidth: .infinity).frame(height: 72)
        .accessibilityLabel("Load history, \(samples.count) samples")
      HStack {
        ForEach(Array(loadAxisLabels(hours: hours).enumerated()), id: \.offset) { index, label in
          if index > 0 { Spacer() }
          Text(label)
        }
      }.font(.caption).monospacedDigit().foregroundStyle(Palette.muted)
    }
  }
  var peak: Double {
    samples.filter {
      let age = now.subtractingReportingOverflow($0.at)
      return !age.overflow && (0...Int64(hours) * 3_600_000).contains(age.partialValue)
    }.map(\.value).max() ?? 0
  }
}
