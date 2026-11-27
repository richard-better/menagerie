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
