import Foundation

/// One line of Nix's `--log-format internal-json` log, as far as a job's log
/// and its trace need it: activities starting and stopping, messages, and the
/// phase a build has reached. Everything else is progress for a progress bar.
enum NixEvent: Equatable {
  case start(Activity)
  case stop(id: UInt64)
  case message(level: Int, text: String)
  /// A build moved on to `phase`, such as `buildPhase`.
  case phase(id: UInt64, phase: String)

  struct Activity: Equatable {
    var id: UInt64
    var parent: UInt64
    var type: ActivityType
    var level: Int
    var text: String
    /// The activity's string fields: a build's derivation, a download's URL,
    /// a substitution's store path and cache.
    var fields: [String]
  }
  /// Nix's activity types, from its `logging.hh`.
  enum ActivityType: Equatable {
    case unknown, copyPath, fileTransfer, realise, copyPaths, builds, build, substitute
    case queryPathInfo
    case other(Int)
    init(_ code: Int) {
      self =
        switch code {
        case 0: .unknown
        case 100: .copyPath
        case 101: .fileTransfer
        case 102: .realise
        case 103: .copyPaths
        case 104: .builds
        case 105: .build
        case 108: .substitute
        case 109: .queryPathInfo
        default: .other(code)
        }
    }
  }

  static let prefix = "@nix "
  /// The event on `line`, or nil for a line that is not Nix's or carries
  /// nothing a log or trace shows.
  static func parse(_ line: Substring) -> NixEvent? {
    guard line.hasPrefix(prefix) else { return nil }
    let json = line.dropFirst(prefix.count)
    guard
      let object = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
      let action = object["action"] as? String
    else { return nil }
    let id = (object["id"] as? NSNumber)?.uint64Value ?? 0
    let type = (object["type"] as? NSNumber)?.intValue ?? 0
    switch action {
    case "start":
      return .start(
        Activity(
          id: id, parent: (object["parent"] as? NSNumber)?.uint64Value ?? 0,
          type: ActivityType(type), level: (object["level"] as? NSNumber)?.intValue ?? 0,
          text: object["text"] as? String ?? "",
          fields: (object["fields"] as? [Any] ?? []).compactMap { $0 as? String }))
    case "stop":
      return .stop(id: id)
    case "msg":
      return .message(
        level: (object["level"] as? NSNumber)?.intValue ?? 0, text: object["msg"] as? String ?? "")
    case "result" where type == 104:
      guard let phase = (object["fields"] as? [Any])?.first as? String else { return nil }
      return .phase(id: id, phase: phase)
    default:
      return nil
    }
  }
  /// Whether `line` is Nix's but worth no parsing: the progress results that
  /// make up most of the log.
  static func isNoise(_ line: Substring) -> Bool {
    line.hasPrefix(prefix + #"{"action":"result""#) && !line.hasSuffix(#""type":104}"#)
  }

  /// The most detailed level Nix prints by default, `lvlInfo`.
  private static let shownLevel = 3
  /// What Nix itself would print for this event when its output is not a
  /// terminal: messages and announced activities at its default verbosity.
  var text: String? {
    switch self {
    case .message(let level, let text) where level <= Self.shownLevel:
      return text + "\n"
    case .start(let activity)
    where activity.level <= Self.shownLevel && !activity.text.isEmpty:
      return activity.text + "...\n"
    default:
      return nil
    }
  }
}
