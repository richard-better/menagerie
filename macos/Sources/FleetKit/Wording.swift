// The words both apps use for a machine's state; see AGENTS.md for why they
// are deliberate.
import Foundation

public func machineSubtitle(_ machine: Machine, uptime: UInt64?) -> String {
  let preset =
    machine.sync.map { "\($0.preset.rawValue) sync" }
    ?? (machine.agent == nil ? "Not managed by Menagerie" : "No sync configured")
  guard let uptime else { return preset }
  return "\(preset) · up \(uptimeText(uptime))"
}
private func uptimeText(_ uptime: UInt64) -> String {
  uptime >= 48 * 3600 ? "\(uptime / 86400)d" : "\(uptime / 3600)h"
}
/// Where a fleet has nothing to sync from, that a machine does not sync is no
/// news: its system says more.
public func unsyncedSubtitle(_ machine: Machine, system: SystemInfo?) -> String {
  guard let system else { return machineSubtitle(machine, uptime: nil) }
  let name = system.os == "Darwin" ? "macOS" : system.os
  let version = system.osVersion.map { " " + $0 } ?? ""
  return "\(name)\(version) · up \(uptimeText(system.uptimeS))"
}
public func loadAxisLabels(hours: Int) -> [String] {
  hours == 1 ? ["-60m", "-45m", "-30m", "-15m", "now"] : ["-24h", "-18h", "-12h", "-6h", "now"]
}
/// What a drift badge such as "↓1" means, in words, for tooltips and VoiceOver.
/// Nil when the machine needs no sync. Drift is counted from `reference`: the
/// Mac compares with its checkout, the phone, which has none, with the branch.
public func driftDescription(_ status: MachineStatus, reference: String = "your checkout")
  -> String?
{
  switch status {
  case .drift(let ahead, let behind, let dirty):
    let commits = { (count: Int) in count == 1 ? "1 commit" : "\(count) commits" }
    return [
      behind > 0 ? "\(commits(behind)) behind \(reference)" : nil,
      ahead > 0 ? "\(commits(ahead)) ahead of \(reference)" : nil,
      dirty ? "modified" : nil,
    ].compactMap { $0 }.joined(separator: ", ")
  case .inSync(dirty: true): return "Modified since it was built"
  default: return nil
  }
}
/// A machine as VoiceOver reads it: name, reachability, and drift.
public func machineAccessibilityLabel(
  _ name: String, status: MachineStatus, reference: String = "your checkout"
) -> String {
  let reach: String? =
    switch status {
    case .noAgent: nil
    default: status.online ? "online" : "offline"
    }
  return [name, reach, driftDescription(status, reference: reference)].compactMap { $0 }.joined(
    separator: ", ")
}
/// Used and total bytes, such as "3.7 GB of 16 GB". Memory counts in binary
/// units, as Activity Monitor does; disks in decimal, as Finder does.
public func usageText(_ usage: Usage, memory: Bool, locale: Locale = .current) -> String {
  let style = ByteCountFormatStyle(style: memory ? .memory : .file).locale(locale)
  return
    "\(Int64(clamping: usage.usedBytes).formatted(style)) of \(Int64(clamping: usage.totalBytes).formatted(style))"
}
/// A size on disk, such as "12.3 GB".
public func bytesText(_ bytes: UInt64, locale: Locale = .current) -> String {
  Int64(clamping: bytes).formatted(ByteCountFormatStyle(style: .file).locale(locale))
}
/// How far a disk scan has got, such as "1,204,331 files, 160 GB".
public func diskProgressText(_ progress: DiskReport.Progress) -> String {
  "\(progress.files.formatted()) files, \(bytesText(progress.bytes))"
}
/// What a finished disk scan found and when, such as "209.9 GB in 3,104,220
/// files · scanned 2 minutes ago".
public func diskScanText(_ scan: DiskScan, report: DiskReport) -> String {
  "\(bytesText(scan.tree.bytes)) in \(scan.files.formatted()) files · \(diskScannedText(scan, report: report))"
}
/// When a disk scan finished, such as "scanned 2 minutes ago", by the agent's
/// clock, which need not match this device's.
public func diskScannedText(_ scan: DiskScan, report: DiskReport) -> String {
  let age = TimeInterval(report.now - scan.finished) / 1000
  let finished = Date().addingTimeInterval(-max(age, 0))
  return "scanned \(finished.formatted(.relative(presentation: .named)))"
}
/// A temperature in the units the person's locale uses.
public func temperatureText(celsius: Double) -> String {
  Measurement(value: celsius, unit: UnitTemperature.celsius).formatted(
    .measurement(
      width: .abbreviated, usage: .weather, numberFormatStyle: .number.precision(.fractionLength(0))
    ))
}
/// Whether a service health line, such as "down · connection refused", reports a failure.
public func serviceIsDown(_ health: String) -> Bool { health.hasPrefix("down") }
/// The toolbar subtitle under a machine's name: how it is managed, its uptime,
/// and the build it runs, such as "home-manager sync · up 40d · generation 3 · fe5550f".
public func machineToolbarSubtitle(_ machine: Machine, report: AgentStatus?) -> String {
  var parts = [machineSubtitle(machine, uptime: report?.probes.system.value?.uptimeS)]
  if let report, report.probes.revision.isFresh(now: report.agent.now),
    let revision = report.probes.revision.value
  {
    if let generation = revision.generation { parts.append("generation \(generation)") }
    parts.append(String(revision.rev.prefix(7)))
  }
  return parts.joined(separator: " · ")
}
