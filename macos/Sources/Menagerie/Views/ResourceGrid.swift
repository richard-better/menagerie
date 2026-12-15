import MenagerieCore
import SwiftUI

/// Memory, disk, battery and temperature as dot meters, in one column beside the
/// load chart on wide windows or in a row or two under it otherwise. The disk's
/// meter opens what fills it.
struct ResourceGrid: View {
  struct Meter: Identifiable {
    var name: String
    var value: String
    var fraction: Double?
    var color: Color
    var action: (() -> Void)? = nil
    var help: String? = nil
    var id: String { name }
  }
  var report: AgentStatus
  var columns: Int
  var showDisk: () -> Void
  var body: some View {
    Grid(horizontalSpacing: 32, verticalSpacing: Metrics.sectionSpacing) {
      ForEach(Array(stride(from: 0, to: meters.count, by: columns)), id: \.self) { start in
        GridRow {
          ForEach(meters[start..<min(start + columns, meters.count)]) { meter in
            let usage = UsageMeter(
              name: meter.name, value: meter.value, fraction: meter.fraction, color: meter.color,
              opensDetail: meter.action != nil)
            if let action = meter.action {
              Button(action: action) {
                usage.padding(6).contentShape(.rect).hoverHighlight()
              }
              .buttonStyle(.plain).padding(-6).help(meter.help ?? "")
            } else {
              usage
            }
          }
        }
      }
    }
  }
  private var meters: [Meter] {
    let probes = report.probes
    let battery = probes.battery.value.map { battery in
      let percent = (battery.percent / 100).formatted(.percent.precision(.fractionLength(0)))
      return Meter(
        name: "Battery", value: battery.charging ? "\(percent), charging" : percent,
        fraction: battery.percent / 100, color: battery.charging ? Palette.green : Palette.ink)
    }
    // A machine with no battery has no battery meter.
    let meters: [Meter?] = [
      Meter(
        name: "Memory",
        value: probes.memory.value.map { usageText($0, memory: true) } ?? "Unavailable",
        fraction: probes.memory.value?.fraction,
        color: usageColor(probes.memory.value?.fraction ?? 0)),
      Meter(
        name: "Disk",
        value: probes.disk.value.map { usageText($0, memory: false) } ?? "Unavailable",
        fraction: probes.disk.value?.fraction,
        color: usageColor(probes.disk.value?.fraction ?? 0), action: showDisk,
        help: "Show what fills the disk"),
      battery,
      Meter(
        name: "Temperature",
        value: probes.temperature.value.map { temperatureText(celsius: $0.celsius) }
          ?? "Unavailable",
        // The meter spans 0 to 100 °C; 80 °C and above is hot.
        fraction: probes.temperature.value.map { $0.celsius / 100 },
        color: (probes.temperature.value?.celsius ?? 0) >= 80 ? Palette.amber : Palette.ink),
    ]
    return meters.compactMap { $0 }
  }
}
