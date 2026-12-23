import Foundation
import MenagerieCore

/// When an agent runs a plugin, in words; nil for one it does not run.
func pluginSchedule(_ plugin: CustomReadings.Plugin) -> String? {
  guard let seconds = plugin.everyS else { return plugin.stays ? "All the time" : nil }
  let every = Duration.seconds(Int64(min(seconds, 31_536_000))).formatted(
    .units(allowed: [.days, .hours, .minutes, .seconds], width: .wide))
  // "Every hour", not "Every 1 hour".
  let one = every.hasPrefix("1 ") && !every.contains(",")
  return "Every " + (one ? String(every.dropFirst(2)) : every)
}
