import MenagerieCore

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
