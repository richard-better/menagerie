import Foundation

/// How a kind of machine is brought up to date: the `sync` part of a plugin.
/// Menagerie's own are in `Plugins/`, in the same form as the owner's, which
/// `docs/extending.md` describes. The device that asks for a sync has the
/// plugin; the machine it runs on needs nothing.
public struct SyncPlugin: Sendable, Equatable {
  /// `sync` in `plugin.json`. The agent checks the owner's (`sync_part.rs`).
  public struct Definition: Decodable, Sendable, Equatable {
    enum CodingKeys: String, CodingKey {
      case apply, rollback, root, path
      case anyCommit = "any_commit"
    }
    /// Commands, one after another, each a program and its arguments.
    public var apply: [[String]]
    public var rollback: [[String]]?
    public var root: Bool
    /// Where root finds the programs on this Mac.
    public var path: String?
    /// Whether `apply` can deploy an older commit too.
    public var anyCommit: Bool
    public init(from decoder: any Decoder) throws {
      let c = try decoder.container(keyedBy: CodingKeys.self)
      apply = try c.decode([[String]].self, forKey: .apply)
      rollback = try c.decodeIfPresent([[String]].self, forKey: .rollback)
      root = try c.decodeIfPresent(Bool.self, forKey: .root) ?? false
      path = try c.decodeIfPresent(String.self, forKey: .path)
      anyCommit = try c.decodeIfPresent(Bool.self, forKey: .anyCommit) ?? false
      guard
        ([apply] + [rollback].compactMap(\.self)).allSatisfy({ steps in
          !steps.isEmpty && steps.allSatisfy { !($0.first ?? "").isEmpty }
        })
      else { throw FleetError("A sync plugin has an empty command") }
    }
  }
  public var id: String
  public var definition: Definition
  /// The scripts the commands name, such as `./apply.sh`.
  public var scripts: [String: String]
  /// What the owner set, by name, for `{settings.name}`.
  public var settings: [String: String]
  public init(
    id: String, definition: Definition, scripts: [String: String] = [:],
    settings: [String: String] = [:]
  ) {
    self.settings = settings
    self.id = id
    self.definition = definition
    self.scripts = scripts
  }

  /// Menagerie's own, by name.
  public static let builtIn: [String: SyncPlugin] = {
    struct Manifest: Decodable { var sync: Definition }
    var plugins: [String: SyncPlugin] = [:]
    for preset in SyncConfiguration.Preset.nix {
      let id = preset.rawValue
      guard
        let file = Bundle.module.url(
          forResource: "plugin", withExtension: "json", subdirectory: "Plugins/\(id)"),
        let manifest = try? JSONDecoder().decode(Manifest.self, from: Data(contentsOf: file))
      else { preconditionFailure("The app is missing its \(id) plugin") }
      plugins[id] = SyncPlugin(id: id, definition: manifest.sync)
    }
    return plugins
  }()

  /// The commands for `action`, or why there are none.
  package func steps(_ action: RebuildAction) throws -> [[String]] {
    switch action {
    case .sync: return definition.apply
    case .build:
      guard definition.anyCommit else { throw FleetError("\(id) deploys only the branch") }
      return definition.apply
    case .rollback:
      guard let rollback = definition.rollback else { throw FleetError("\(id) has no rollback") }
      return rollback
    }
  }

  /// The commands as lines of a shell script, `values` being shell words.
  package func shell(_ steps: [[String]], values: [String: String]) throws -> String {
    try PluginCommands.shell(
      steps, of: id, scripts: scripts, settings: settings, values: values, root: definition.root)
  }

  /// The commands to run as root on this Mac, `values` being plain text.
  public func programs(_ steps: [[String]], values: [String: String]) throws -> [[String]] {
    try steps.map { step in
      var words = step.map { PluginCommands.fill($0, values) }
      guard !words[0].hasPrefix("/") else { return words }
      guard let path = definition.path else {
        throw FleetError("\(id) needs a path to find \(words[0]) in as root")
      }
      words[0] = path + "/" + words[0]
      return words
    }
  }
}
