import FleetKit
import Foundation

/// A plugin in this Mac's folder, or the agent's own.
public struct LocalPlugin: Decodable, Sendable, Equatable, Identifiable {
  enum CodingKeys: String, CodingKey {
    case digest, run, sync, scripts, settings, values, title, description, icon, choice, machine
  }
  /// Something the plugin lets its owner set.
  public struct Setting: Decodable, Sendable, Equatable, Identifiable {
    enum CodingKeys: String, CodingKey {
      case name, label, help, kind, options
      case defaultValue = "default"
    }
    public var name: String
    public var label: String
    public var help: String?
    public var defaultValue: String?
    public var kind: Kind
    /// What a `list` offers.
    public var options: [Option]
    public var id: String { name }
    public enum Kind: String, Decodable, Sendable { case text, `switch`, list, folder }
    public struct Option: Decodable, Sendable, Equatable {
      public var value: String
      public var label: String
    }
  }
  public var info: CustomReadings.Plugin
  /// The fingerprint of its files; nil for the agent's own.
  public var digest: String?
  /// The program the agent runs, and its arguments.
  public var run: [String]?
  public var sync: SyncPlugin.Definition?
  public var choice: ChoicePlugin.Definition?
  /// Where the choice is made, once the owner has said.
  public var machine: String?
  public var scripts: [String: String]
  public var settings: [Setting]
  /// What they are now, with the defaults for those not set.
  public var values: [String: String]
  public var id: String { info.id }
  /// How it presents itself; its folder's name when it does not.
  public var title: String
  public var description: String?
  /// The name of an SF Symbol, which need not exist.
  public var icon: String?
  public init(from decoder: any Decoder) throws {
    info = try CustomReadings.Plugin(from: decoder)
    let c = try decoder.container(keyedBy: CodingKeys.self)
    digest = try c.decodeIfPresent(String.self, forKey: .digest)
    run = try c.decodeIfPresent([String].self, forKey: .run)
    sync = try c.decodeIfPresent(SyncPlugin.Definition.self, forKey: .sync)
    choice = try c.decodeIfPresent(ChoicePlugin.Definition.self, forKey: .choice)
    machine = try c.decodeIfPresent(String.self, forKey: .machine)
    scripts = try c.decode([String: String].self, forKey: .scripts)
    settings = try c.decode([Setting].self, forKey: .settings)
    values = try c.decode([String: String].self, forKey: .values)
    title = try c.decodeIfPresent(String.self, forKey: .title) ?? info.id
    description = try c.decodeIfPresent(String.self, forKey: .description)
    icon = try c.decodeIfPresent(String.self, forKey: .icon)
  }
  /// Whether its files make a plugin; `info.problem` says what is wrong if not.
  public var isUsable: Bool { run != nil || sync != nil || choice != nil }
  /// What to sync with, once it is turned on.
  public var syncPlugin: SyncPlugin? {
    guard info.on, !info.builtIn, let sync, isSet else { return nil }
    return SyncPlugin(id: id, definition: sync, scripts: scripts, settings: values)
  }
  /// What to choose with, once it is turned on.
  public var choicePlugin: ChoicePlugin? {
    guard info.on, let choice, let machine, isSet else { return nil }
    return ChoicePlugin(
      id: id, definition: choice, machine: machine, scripts: scripts, settings: values)
  }
  private var isSet: Bool { settings.allSatisfy { values[$0.name] != nil } }
  /// What its owner has to say before it can do anything, by label.
  public var missing: [String] {
    (choice != nil && machine == nil ? ["Machine"] : [])
      + settings.filter { values[$0.name] == nil }.map(\.label)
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
  /// Gives a setting a value, or with none its default again.
  @concurrent public func set(_ name: String, of id: String, to value: String?) async throws {
    _ = try run(["--set-plugin", id, name] + [value].compactMap(\.self))
  }
  private func run(_ arguments: [String]) throws -> String {
    var command = Command(agent, arguments, timeout: 10)
    command.environment = environment
    return try Runner.run(command).checked()
  }
}
