import Foundation

/// A line a sync prints to say that a piece of its work starts or ends, for the
/// trace: `@menagerie {"start":"web","name":"Restart web","kind":"deploy"}` and
/// `@menagerie {"stop":"web"}`. Any tool's sync can print them, on whatever
/// machine it runs. `docs/extending.md` describes them.
enum TaskEvent: Equatable {
  case start(id: String, name: String, work: Trace.Span.Work, parent: String?)
  case stop(id: String)

  static let prefix = "@menagerie "
  private static let longest = 120
  /// The event on `line`; nil for a line that is none, which is shown as it is.
  static func parse(_ line: Substring) -> TaskEvent? {
    guard line.hasPrefix(prefix),
      let object = try? JSONSerialization.jsonObject(
        with: Data(line.dropFirst(prefix.count).utf8)) as? [String: Any]
    else { return nil }
    if let id = object["stop"] as? String { return .stop(id: id) }
    guard let id = object["start"] as? String, id.count <= longest else { return nil }
    let name = String(
      (object["name"] as? String ?? id).prefix(longest).map { $0.isNewline ? " " : $0 }
    ).trimmingCharacters(in: .whitespaces)
    guard !name.isEmpty else { return nil }
    return .start(
      id: id, name: name,
      // A kind of a later version is still work.
      work: (object["kind"] as? String).flatMap(Trace.Span.Work.init) ?? .other,
      parent: object["parent"] as? String)
  }
  /// What the log shows for it.
  var text: String? {
    if case .start(_, let name, _, _) = self { name + "...\n" } else { nil }
  }
}
