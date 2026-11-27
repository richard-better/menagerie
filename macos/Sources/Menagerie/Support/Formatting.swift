import Foundation
import MenagerieCore
import SwiftUI

func machineSubtitle(_ machine: Machine, uptime: UInt64?) -> String {
  let preset =
    machine.sync.map { "\($0.preset.rawValue) sync" }
    ?? (machine.agent == nil ? "Not managed by Menagerie" : "No sync configured")
  guard let uptime else { return preset }
  let duration = uptime >= 48 * 3600 ? "\(uptime / 86400)d" : "\(uptime / 3600)h"
  return "\(preset) · up \(duration)"
}
func loadAxisLabels(hours: Int) -> [String] {
  hours == 1 ? ["-60m", "-45m", "-30m", "-15m", "now"] : ["-24h", "-18h", "-12h", "-6h", "now"]
}
/// What a drift badge such as "↓1" means, in words, for tooltips and VoiceOver.
/// Nil when the machine needs no sync.
func driftDescription(_ status: MachineStatus) -> String? {
  switch status {
  case .drift(let ahead, let behind, let dirty):
    let commits = { (count: Int) in count == 1 ? "1 commit" : "\(count) commits" }
    return [
      behind > 0 ? "\(commits(behind)) behind your checkout" : nil,
      ahead > 0 ? "\(commits(ahead)) ahead of your checkout" : nil,
      dirty ? "modified" : nil,
    ].compactMap { $0 }.joined(separator: ", ")
  case .inSync(dirty: true): return "Modified since it was built"
  default: return nil
  }
}
/// A machine as VoiceOver reads it: name, reachability, and drift.
func machineAccessibilityLabel(_ name: String, status: MachineStatus) -> String {
  let reach: String? =
    switch status {
    case .noAgent: nil
    default: status.online ? "online" : "offline"
    }
  return [name, reach, driftDescription(status)].compactMap { $0 }.joined(separator: ", ")
}
/// Used and total bytes, such as "3.7 GB of 16 GB". Memory counts in binary
/// units, as Activity Monitor does; disks in decimal, as Finder does.
func usageText(_ usage: Usage, memory: Bool, locale: Locale = .current) -> String {
  let style = ByteCountFormatStyle(style: memory ? .memory : .file).locale(locale)
  return
    "\(Int64(clamping: usage.usedBytes).formatted(style)) of \(Int64(clamping: usage.totalBytes).formatted(style))"
}
/// Ink while there is room, amber when filling up, red when nearly full.
func usageColor(_ fraction: Double) -> Color {
  fraction > 0.95 ? Palette.red : fraction > 0.85 ? Palette.amber : Palette.ink
}
/// A temperature in the units the person's locale uses.
func temperatureText(celsius: Double) -> String {
  Measurement(value: celsius, unit: UnitTemperature.celsius).formatted(
    .measurement(
      width: .abbreviated, usage: .weather, numberFormatStyle: .number.precision(.fractionLength(0))
    ))
}
/// Whether a service health line, such as "down · connection refused", reports a failure.
func serviceIsDown(_ health: String) -> Bool { health.hasPrefix("down") }
/// The toolbar subtitle under a machine's name: how it is managed, its uptime,
/// and the build it runs, such as "home-manager sync · up 40d · generation 3 · fe5550f".
func machineToolbarSubtitle(_ machine: Machine, report: AgentStatus?) -> String {
  var parts = [machineSubtitle(machine, uptime: report?.probes.system.value?.uptimeS)]
  if let report, report.probes.revision.isFresh(now: report.agent.now),
    let revision = report.probes.revision.value
  {
    if let generation = revision.generation { parts.append("generation \(generation)") }
    parts.append(String(revision.rev.prefix(7)))
  }
  return parts.joined(separator: " · ")
}
