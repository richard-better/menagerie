import Foundation

/// A plugin in the Mac's folder, or the agent's own, as the agent lists it.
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
