import MenagerieCore
import SwiftUI

/// The current load first, then its history over the last hour or day.
struct LoadSection: View {
  var report: AgentStatus
  var chartHeight: CGFloat = 72
  @State private var hours = 24
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(alignment: .firstTextBaseline) {
        Text("Load").font(Metrics.heading)
        if let load = report.probes.load.value {
          Text(load.one, format: .number.precision(.fractionLength(2)))
            .font(.title.weight(.medium)).monospacedDigit().contentTransition(.numericText())
          Text("on \(load.cpus) CPUs").foregroundStyle(Palette.muted)
        } else {
          Text("Unavailable").foregroundStyle(Palette.muted)
        }
        Spacer()
        Picker("History", selection: $hours) {
          Text("1 Hour").tag(1)
          Text("24 Hours").tag(24)
        }
        .pickerStyle(.segmented).labelsHidden().fixedSize().tint(.secondary)
      }.lineLimit(1).minimumScaleFactor(0.85)
      LoadChart(
        history: LoadHistory(
          samples: report.loadHistory.map { .init(at: $0.at, value: $0.value) },
          now: report.agent.now, hours: hours),
        cpus: Int(report.probes.load.value?.cpus ?? 1), height: chartHeight)
    }
  }
}
