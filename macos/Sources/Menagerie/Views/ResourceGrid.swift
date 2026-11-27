import MenagerieCore
import SwiftUI

/// Memory, disk, battery and temperature as dot meters, in one column beside the
/// load chart on wide windows or two columns under it otherwise.
struct ResourceGrid: View {
  struct Meter: Identifiable {
    var name: String
    var value: String
    var fraction: Double?
    var color: Color
    var id: String { name }
  }
  var report: AgentStatus
  var columns: Int
  var body: some View {
    Grid(horizontalSpacing: 32, verticalSpacing: Metrics.sectionSpacing) {
      ForEach(Array(stride(from: 0, to: meters.count, by: columns)), id: \.self) { start in
        GridRow {
          ForEach(meters[start..<min(start + columns, meters.count)]) { meter in
            UsageMeter(
              name: meter.name, value: meter.value, fraction: meter.fraction, color: meter.color)
          }
        }
      }
    }
  }
  private var meters: [Meter] {
    let probes = report.probes
    return [
      Meter(
        name: "Memory",
        value: probes.memory.value.map { usageText($0, memory: true) } ?? "Unavailable",
        fraction: probes.memory.value?.fraction,
        color: usageColor(probes.memory.value?.fraction ?? 0)),
      Meter(
        name: "Disk",
        value: probes.disk.value.map { usageText($0, memory: false) } ?? "Unavailable",
        fraction: probes.disk.value?.fraction,
        color: usageColor(probes.disk.value?.fraction ?? 0)),
      Meter(
        name: "Battery",
        value: probes.battery.value.map {
          let percent = ($0.percent / 100).formatted(.percent.precision(.fractionLength(0)))
          return $0.charging ? "\(percent), charging" : percent
        } ?? "None",
        fraction: probes.battery.value.map { $0.percent / 100 },
        color: probes.battery.value?.charging == true ? Palette.green : Palette.ink),
      Meter(
        name: "Temperature",
        value: probes.temperature.value.map { temperatureText(celsius: $0.celsius) }
          ?? "Unavailable",
        // The meter spans 0 to 100 °C; 80 °C and above is hot.
        fraction: probes.temperature.value.map { $0.celsius / 100 },
        color: (probes.temperature.value?.celsius ?? 0) >= 80 ? Palette.amber : Palette.ink),
    ]
  }
}
