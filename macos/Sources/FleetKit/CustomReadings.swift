import Foundation

/// What an agent reports at `GET /readings`: the rows its plugins have, and the
/// plugins themselves. `docs/extending.md` describes them.
public struct CustomReadings: Decodable, Sendable, Equatable {
  /// One plugin's rows.
  public struct Reading: Decodable, Sendable, Equatable {
    enum CodingKeys: String, CodingKey {
      case id, rows, problem
      case ageMS = "age_ms"
      case maxAgeS = "max_age_s"
    }
    public var id: String
    /// How old they were when the agent answered.
    public var ageMS: UInt64
    public var maxAgeS: UInt64
    public var rows: [Row]
    /// Why there are none.
    public var problem: String?
  }
  public struct Row: Decodable, Sendable, Equatable {
    public var label: String
    public var value: String
    public var state: String
  }
  /// One row as the apps show it.
  public struct Line: Sendable, Equatable, Identifiable {
    public var id: String
    public var label: String
    public var value: String
    public var needsAttention: Bool
    /// More about it, for a tooltip or VoiceOver.
    public var detail: String?
  }
  /// A plugin of the machine's agent, and how it is doing.
  public struct Plugin: Decodable, Sendable, Equatable, Identifiable {
    enum CodingKeys: String, CodingKey {
      case id, title, on, problem, changed, syncs, chooses, stays
      case builtIn = "built_in"
      case everyS = "every_s"
      case ageMS = "age_ms"
    }
    public var id: String
    /// What it calls itself, if anything.
    public var title: String?
    /// What to call it: another machine chose this.
    public var name: String { CustomReadings.clean(title ?? id) }
    public var builtIn: Bool
    public var on: Bool
    /// It was turned on, and its files have changed since.
    public var changed: Bool
    /// The Mac app can sync machines with it.
    public var syncs: Bool
    /// The Mac app offers a choice with it.
    public var chooses: Bool
    /// It stays running instead of running every so often.
    public var stays: Bool
    /// Whether the agent runs it, for what it has to say.
    public var runs: Bool { stays || everyS != nil }
    public var everyS: UInt64?
    public var ageMS: UInt64?
    public var problem: String?
    /// An agent of another version may not say all of this, and what it does say
    /// must not be lost for it.
    public init(from decoder: any Decoder) throws {
      let c = try decoder.container(keyedBy: CodingKeys.self)
      func flag(_ key: CodingKeys) throws -> Bool {
        try c.decodeIfPresent(Bool.self, forKey: key) ?? false
      }
      id = try c.decode(String.self, forKey: .id)
      title = try c.decodeIfPresent(String.self, forKey: .title)
      builtIn = try flag(.builtIn)
      on = try flag(.on)
      changed = try flag(.changed)
      syncs = try flag(.syncs)
      chooses = try flag(.chooses)
      stays = try flag(.stays)
      everyS = try c.decodeIfPresent(UInt64.self, forKey: .everyS)
      ageMS = try c.decodeIfPresent(UInt64.self, forKey: .ageMS)
      problem = try c.decodeIfPresent(String.self, forKey: .problem)
    }
  }
  public var version: Int
  public var readings: [Reading]
  public var plugins: [Plugin]?

  /// Agents and scripts on other machines are not trusted to keep to the
  /// limits the agent checks.
  static let maximumReadings = 64
  static let maximumRows = 8
  static let maximumText = 80
  static let byteLimit = 1024 * 1024

  public static func decode(_ data: Data) throws -> CustomReadings {
    let answer = try JSONDecoder().decode(CustomReadings.self, from: data)
    guard answer.version == 1 else {
      throw FleetError("Unsupported readings version \(answer.version)")
    }
    return answer
  }

  /// The rows to show. One out of date asks for attention whatever it says,
  /// since the script that wrote it may have stopped.
  public var lines: [Line] { lines(of: nil) }
  /// Those of one plugin.
  public func lines(of id: String?) -> [Line] {
    readings.prefix(Self.maximumReadings).enumerated().flatMap { place, reading -> [Line] in
      if let id, reading.id != id { return [] }
      let plugin = plugins?.first { $0.id == reading.id }
      if let problem = reading.problem {
        return [
          Line(
            id: "\(place)", label: plugin?.name ?? Self.clean(reading.id), value: "Failed",
            needsAttention: true, detail: String(problem.prefix(300)))
        ]
      }
      let old = reading.ageMS / 1000 > reading.maxAgeS
      let age = Duration.seconds(Int64(min(reading.ageMS / 1000, 315_360_000))).formatted(
        .units(allowed: [.days, .hours, .minutes], width: .wide, maximumUnitCount: 1))
      // Rows that are kept while the plugin fails say why they are old, once.
      let why = old ? plugin?.problem : nil
      return reading.rows.prefix(Self.maximumRows).enumerated().map { index, row in
        Line(
          id: "\(place)/\(index)", label: Self.clean(row.label),
          value: Self.clean(row.value) + (old ? " · \(age) old" : ""),
          needsAttention: old || row.state != "ok",
          detail: index == 0 ? why.map { String($0.prefix(300)) } : nil)
      }
    }
  }
  private static func clean(_ text: String) -> String {
    String(
      text.prefix(maximumText).map { character in
        character.unicodeScalars.contains { $0.properties.generalCategory == .control }
          ? " " : character
      })
  }
}
