import Foundation

/// Something to pick on a machine, such as the country each device leaves from:
/// the `choice` part of a plugin, with what its owner set. The agent checks it
/// (`choice_part.rs`). Like a sync, it is this device's, and the machine it runs
/// on needs nothing.
public struct ChoicePlugin: Sendable, Equatable, Identifiable {
  /// `choice` in `plugin.json`.
  public struct Definition: Decodable, Sendable, Equatable {
    public var title: String
    public var list: [String]
    public var set: [String]
    public init(title: String, list: [String], set: [String]) {
      self.title = title
      self.list = list
      self.set = set
    }
  }
  public var id: String
  public var definition: Definition
  /// The machine it runs on, by its name in the fleet.
  public var machine: String
  var scripts: [String: String]
  var settings: [String: String]
  public init(
    id: String, definition: Definition, machine: String, scripts: [String: String],
    settings: [String: String]
  ) {
    self.id = id
    self.definition = definition
    self.machine = machine
    self.scripts = scripts
    self.settings = settings
  }

  /// Comes before what `list` prints, after whatever a login shell says.
  static let marker = "menagerie-choice"
  /// What a shell on the machine reads to print what there is to choose.
  public func listScript() throws -> String { try script(definition.list, [:]) }
  /// What it reads to set `option` for `subject`, both as `list` gave them.
  public func setScript(subject: String, option: String) throws -> String {
    try script(
      definition.set, ["subject": shellQuote(subject), "option": shellQuote(option)])
  }
  private func script(_ command: [String], _ values: [String: String]) throws -> String {
    var values = values
    values["home"] = "\"$HOME\""
    values["machine"] = shellQuote(machine)
    let line = try PluginCommands.shell(
      [command], of: id, scripts: scripts, settings: settings, values: values)
    // Read whole before it runs, so nothing in it can read the rest as input.
    return "{\necho \(Self.marker)\n\(line)\n} </dev/null\n"
  }
}

/// What a choice has to offer, as its `list` command printed it.
public struct ChoiceList: Decodable, Sendable, Equatable {
  public struct Option: Decodable, Sendable, Equatable, Identifiable {
    public var id: String
    public var label: String
    public init(id: String, label: String) {
      self.id = id
      self.label = label
    }
  }
  /// What an option is chosen for.
  public struct Subject: Decodable, Sendable, Equatable, Identifiable {
    public var id: String
    public var label: String
    public var option: String?
    public init(id: String, label: String, option: String?) {
      self.id = id
      self.label = label
      self.option = option
    }
  }
  public var version: Int
  public var options: [Option]
  public var subjects: [Subject]
  public init(options: [Option], subjects: [Subject]) {
    version = 1
    self.options = options
    self.subjects = subjects
  }

  /// The subject that is the device at `addresses` on the tailnet.
  public func subject(at addresses: some Collection<String>) -> Subject? {
    subjects.first { addresses.contains($0.id) }
  }
  /// The subject called `name`, where nothing better says who is who: only if a
  /// single one has it.
  public func subject(called name: String) -> Subject? {
    let named = subjects.filter { $0.label.caseInsensitiveCompare(name) == .orderedSame }
    return named.count == 1 ? named[0] : nil
  }

  static let maximumEntries = 64
  /// Another machine printed this, and its IDs go back to it as arguments: only
  /// what could stand in one is let in.
  public static func parse(_ output: String) throws -> ChoiceList {
    guard let marker = output.range(of: ChoicePlugin.marker + "\n") else {
      throw FleetError("The plugin did not run")
    }
    let list: ChoiceList
    do {
      list = try JSONDecoder().decode(
        ChoiceList.self, from: Data(output[marker.upperBound...].utf8))
    } catch { throw FleetError("The plugin’s list is not what it should be") }
    let entries = list.options.map { ($0.id, $0.label) } + list.subjects.map { ($0.id, $0.label) }
    guard list.version == 1, list.options.count <= maximumEntries,
      list.subjects.count <= maximumEntries,
      Set(list.options.map(\.id)).count == list.options.count,
      Set(list.subjects.map(\.id)).count == list.subjects.count,
      entries.allSatisfy({
        isPlain($0, most: 100) && $0.unicodeScalars.first != "-" && isPlain($1, most: 40)
      })
    else { throw FleetError("The plugin’s list is not what it should be") }
    return list
  }
  private static func isPlain(_ text: String, most: Int) -> Bool {
    !text.isEmpty && text.unicodeScalars.count <= most
      && text.unicodeScalars.allSatisfy {
        switch $0.properties.generalCategory {
        case .control, .format, .lineSeparator, .paragraphSeparator, .surrogate, .unassigned,
          .privateUse:
          false
        default: true
        }
      }
  }
}
