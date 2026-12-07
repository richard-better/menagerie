import Foundation

/// A span of time as a trace shows it: `<1s`, `9s`, `4m 05s`, `1h 02m`.
func durationText(_ seconds: TimeInterval) -> String {
  let whole = Int(seconds.rounded())
  if seconds < 0.5 { return "<1s" }
  if whole < 60 { return "\(whole)s" }
  if whole < 3600 { return "\(whole / 60)m " + String(format: "%02ds", whole % 60) }
  return "\(whole / 3600)h " + String(format: "%02dm", whole % 3600 / 60)
}
