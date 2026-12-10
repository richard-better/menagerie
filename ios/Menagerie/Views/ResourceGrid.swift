import FleetKit
import SwiftUI

/// Memory, disk, battery and temperature as dot meters in two columns. Ink
/// while there is room, amber when filling up or hot, red when nearly full.
/// The disk's meter opens what fills it.
struct ResourceGrid: View {
  struct Meter: Identifiable {
    var name: String
    var value: String
    var fraction: Double?
    var color: Color
    var opens: DiskRoute? = nil
    var id: String { name }
  }
  var report: AgentStatus
  /// The disk the disk's meter opens, as a sheet; nil for a machine whose
  /// disk cannot be scanned.
  var disk: DiskRoute?
  /// The disk open over the machine.
  @State private var sheet: DiskRoute?
  var body: some View {
    Grid(horizontalSpacing: 24, verticalSpacing: 18) {
      ForEach(Array(stride(from: 0, to: meters.count, by: 2)), id: \.self) { start in
        GridRow {
          ForEach(meters[start..<min(start + 2, meters.count)]) { meter in
            let usage = UsageMeter(
              name: meter.name, value: meter.value, fraction: meter.fraction, color: meter.color,
              opens: meter.opens != nil)
            if let route = meter.opens {
              Button {
                sheet = route
              } label: {
                usage.contentShape(.rect)
              }.buttonStyle(.plain)
            } else {
              usage
            }
          }
        }
      }
    }
    .sheet(item: $sheet) { route in
      NavigationStack { DiskScreen(name: route.machine) }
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
    let celsius = probes.temperature.value?.celsius
    let meters: [Meter?] = [
      Meter(
        name: "Memory",
        value: probes.memory.value.map { usageText($0, memory: true) } ?? "Unavailable",
        fraction: probes.memory.value?.fraction, color: color(probes.memory.value?.fraction)),
      Meter(
        name: "Disk",
        value: probes.disk.value.map { usageText($0, memory: false) } ?? "Unavailable",
        fraction: probes.disk.value?.fraction, color: color(probes.disk.value?.fraction),
        opens: disk),
      battery,
      Meter(
        name: "Temperature", value: celsius.map(temperatureText) ?? "Unavailable",
        fraction: celsius.map { $0 / 100 },
        color: (celsius ?? 0) >= 80 ? Palette.amber : Palette.ink),
    ]
    return meters.compactMap { $0 }
  }
  private func color(_ fraction: Double?) -> Color {
    let fraction = fraction ?? 0
    return fraction > 0.95 ? Palette.red : fraction > 0.8 ? Palette.amber : Palette.ink
  }
}
