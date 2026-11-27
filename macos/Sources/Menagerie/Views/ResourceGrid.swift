import MenagerieCore
import SwiftUI

/// Memory, disk, battery and temperature as dot meters in two columns.
struct ResourceGrid: View {
  var report: AgentStatus
  var body: some View {
    let probes = report.probes
    Grid(horizontalSpacing: 32, verticalSpacing: Metrics.sectionSpacing) {
      GridRow {
        UsageMeter(
          name: "Memory",
          value: probes.memory.value.map { usageText($0, memory: true) } ?? "Unavailable",
          fraction: probes.memory.value?.fraction,
          color: usageColor(probes.memory.value?.fraction ?? 0))
        UsageMeter(
          name: "Disk",
          value: probes.disk.value.map { usageText($0, memory: false) } ?? "Unavailable",
          fraction: probes.disk.value?.fraction,
          color: usageColor(probes.disk.value?.fraction ?? 0))
      }
      GridRow {
        UsageMeter(
          name: "Battery",
          value: probes.battery.value.map {
            let percent = ($0.percent / 100).formatted(.percent.precision(.fractionLength(0)))
            return $0.charging ? "\(percent), charging" : percent
          } ?? "None",
          fraction: probes.battery.value.map { $0.percent / 100 },
          color: probes.battery.value?.charging == true ? Palette.green : Palette.ink)
        UsageMeter(
          name: "Temperature",
          value: probes.temperature.value.map { temperatureText(celsius: $0.celsius) }
            ?? "Unavailable",
          // The meter spans 0 to 100 °C; 80 °C and above is hot.
          fraction: probes.temperature.value.map { $0.celsius / 100 },
          color: (probes.temperature.value?.celsius ?? 0) >= 80 ? Palette.amber : Palette.ink)
      }
    }
  }
}
