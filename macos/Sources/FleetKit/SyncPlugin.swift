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
  public init(id: String, definition: Definition, scripts: [String: String] = [:]) {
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

  /// `word` with each `{name}` that has a value replaced, and the text between
  /// them passed through `text`.
  static func fill(
    _ word: String, _ values: [String: String], text: (String) -> String = { $0 }
  ) -> String {
    var filled = ""
    var plain = ""
    var rest = Substring(word)
    while let character = rest.first {
      if character == "{", let end = rest.firstIndex(of: "}"),
        let value = values[String(rest[rest.index(after: rest.startIndex)..<end])]
      {
        if !plain.isEmpty { filled += text(plain) }
        plain = ""
        filled += value
        rest = rest[rest.index(after: end)...]
      } else {
        plain.append(character)
        rest.removeFirst()
      }
    }
    return plain.isEmpty ? filled : filled + text(plain)
  }

  /// The commands as lines of a shell script, `values` being shell words.
  func shell(_ steps: [[String]], values: [String: String]) throws -> String {
    try steps.map { step in
      var words = step.map { word in
        word.isEmpty ? "''" : Self.fill(word, values, text: Self.quoted)
      }
      if step[0].hasPrefix("./") {
        words.replaceSubrange(0...0, with: ["sh -c", shellQuote(try script(step[0])), words[0]])
      }
      return (definition.root ? "sudo -n " : "") + words.joined(separator: " ")
    }.joined(separator: " || exit 1\n")
  }
  /// Plain words stay as they are, which keeps the script readable.
  private static func quoted(_ text: String) -> String {
    text.wholeMatch(of: /[A-Za-z0-9_.\/:@%+,=-]+/) == nil ? shellQuote(text) : text
  }

  /// The commands to run as root on this Mac, `values` being plain text.
  public func programs(_ steps: [[String]], values: [String: String]) throws -> [[String]] {
    try steps.map { step in
      if let needed = step.lazy.flatMap({ word in
        ["rev"].filter { word.contains("{\($0)}") && values[$0] == nil }
      }).first {
        throw FleetError("\(id) uses {\(needed)}, which root on this Mac is not told")
      }
      var words = step.map { Self.fill($0, values) }
      if step[0].hasPrefix("./") {
        words.replaceSubrange(0...0, with: ["/bin/sh", "-c", try script(step[0]), words[0]])
      } else if !words[0].hasPrefix("/") {
        guard let path = definition.path else {
          throw FleetError("\(id) needs a path to find \(words[0]) in as root")
        }
        words[0] = path + "/" + words[0]
      }
      return words
    }
  }
  private func script(_ name: String) throws -> String {
    guard let text = scripts[name] else { throw FleetError("\(id) has no script \(name)") }
    return text
  }
}
