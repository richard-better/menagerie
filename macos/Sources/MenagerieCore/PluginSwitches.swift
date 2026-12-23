import FleetKit
import Foundation

/// The plugins turned off on this Mac: a JSON list of names that its agent
/// reads (`crates/agent/src/plugins.rs`). Other machines' are their own.
public struct PluginSwitches: Sendable {
  public let path: String
  public init(path: String = PluginSwitches.path) { self.path = path }
  public static var path: String {
    let state =
      ProcessInfo.processInfo.environment["XDG_STATE_HOME"].flatMap { $0.isEmpty ? nil : $0 }
      ?? NSHomeDirectory() + "/.local/state"
    return state + "/menagerie/plugins-off.json"
  }
  /// Where this Mac's own plugins are.
  public static var folder: String {
    let config =
      ProcessInfo.processInfo.environment["XDG_CONFIG_HOME"].flatMap { $0.isEmpty ? nil : $0 }
      ?? NSHomeDirectory() + "/.config"
    return config + "/menagerie/plugins"
  }
  public func off() throws -> Set<String> {
    guard FileManager.default.fileExists(atPath: path) else { return [] }
    return try JSONDecoder().decode(
      Set<String>.self, from: Data(contentsOf: URL(fileURLWithPath: path)))
  }
  public func turn(_ id: String, on: Bool) throws {
    var off = try off()
    if on { off.remove(id) } else { off.insert(id) }
    try FileManager.default.createDirectory(
      atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
    try JSONEncoder().encode(off.sorted()).write(
      to: URL(fileURLWithPath: path), options: .atomic)
  }
}
