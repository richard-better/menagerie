import FleetKit
import Foundation

/// A plugin in this Mac's folder, or the agent's own.
public struct LocalPlugin: Decodable, Sendable, Equatable, Identifiable {
  enum CodingKeys: String, CodingKey { case digest, run, sync, scripts }
  public var info: CustomReadings.Plugin
  /// The fingerprint of its files; nil for the agent's own.
  public var digest: String?
  /// The program the agent runs, and its arguments.
  public var run: [String]?
  public var sync: SyncPlugin.Definition?
  public var scripts: [String: String]
  public var id: String { info.id }
  public init(from decoder: any Decoder) throws {
    info = try CustomReadings.Plugin(from: decoder)
    let c = try decoder.container(keyedBy: CodingKeys.self)
    digest = try c.decodeIfPresent(String.self, forKey: .digest)
    run = try c.decodeIfPresent([String].self, forKey: .run)
    sync = try c.decodeIfPresent(SyncPlugin.Definition.self, forKey: .sync)
    scripts = try c.decode([String: String].self, forKey: .scripts)
  }
  /// What to sync with, once it is turned on.
  public var syncPlugin: SyncPlugin? {
    guard info.on, !info.builtIn, let sync else { return nil }
    return SyncPlugin(id: id, definition: sync, scripts: scripts)
  }
}

/// This Mac's plugins, through the agent that ships in the app: it alone checks
/// a plugin's files and keeps what is turned on, whichever agent is running.
public struct LocalPlugins: Sendable {
  let agent: String
  /// For tests: where else to look and keep things.
  var environment: [String: String]?
  public init(agent: String) { self.agent = agent }
  /// Nil in a build without the agent, such as `swift run`.
  public init?(bundle: Bundle = .main) {
    let agent = bundle.bundleURL.appending(path: "Contents/MacOS/menagerie-agent").path
    guard FileManager.default.isExecutableFile(atPath: agent) else { return nil }
    self.init(agent: agent)
  }
  public static var folder: String {
    let config =
      ProcessInfo.processInfo.environment["XDG_CONFIG_HOME"].flatMap { $0.isEmpty ? nil : $0 }
      ?? NSHomeDirectory() + "/.config"
    return config + "/menagerie/plugins"
  }
  @concurrent public func list() async throws -> [LocalPlugin] {
    try JSONDecoder().decode([LocalPlugin].self, from: Data(run(["--plugins"]).utf8))
  }
  /// Turns `plugin` on with the files it was shown with, and no others.
  @concurrent public func turnOn(_ plugin: LocalPlugin) async throws {
    if plugin.info.builtIn {
      _ = try run(["--turn-on-plugin", plugin.id])
      return
    }
    guard let digest = plugin.digest else {
      throw FleetError("Could not read \(plugin.id)’s files")
    }
    _ = try run(["--turn-on-plugin", plugin.id, digest])
  }
  @concurrent public func turnOff(_ id: String) async throws {
    _ = try run(["--turn-off-plugin", id])
  }
  private func run(_ arguments: [String]) throws -> String {
    var command = Command(agent, arguments, timeout: 10)
    command.environment = environment
    return try Runner.run(command).checked()
  }
}
