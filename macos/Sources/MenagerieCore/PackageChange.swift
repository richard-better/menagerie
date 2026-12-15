import Foundation

/// Group names like Nix's parseDrvName, retaining every output even when versions coincide.
public struct PackageChange: Identifiable, Sendable {
  public let id: String
  public let old: [NixComparison.Entry]
  public let new: [NixComparison.Entry]
  public let delta: Int64
  public let label: String

  static func split(_ name: String) -> (String, String) {
    if let match = name.firstMatch(of: /-[^a-zA-Z]/) {
      let i = match.range.lowerBound
      return (String(name[..<i]), String(name[name.index(after: i)...]))
    }
    return (name, "")
  }

  public static func changes(_ entries: [NixComparison.Entry]) -> [Self] {
    let groups = Dictionary(grouping: entries) { split($0.name).0 }
    return groups.compactMap { name, items -> Self? in
      let old = items.filter { $0.change == .removed }
      let new = items.filter { $0.change == .added }
      guard !old.isEmpty || !new.isEmpty else { return nil }
      let delta = new.reduce(0) { $0 + $1.size } - old.reduce(0) { $0 + $1.size }
      func versions(_ entries: [NixComparison.Entry]) -> String {
        let raw = Set(entries.map { split($0.name).1 })
        let versions = raw.filter { version in
          !raw.contains { base in
            !base.isEmpty && version.hasPrefix(base + "-")
              && ["lib", "dev", "doc", "man", "bin", "out", "fish-completions"].contains(
                String(version.dropFirst(base.count + 1)))
          }
        }
        return versions.sorted().map { $0.isEmpty && versions.count > 1 ? "unversioned" : $0 }
          .joined(separator: ", ")
      }
      let left = versions(items.filter { $0.change != .added })
      let right = versions(items.filter { $0.change != .removed })
      let label: String
      if !items.contains(where: { $0.change != .added }) {
        label = "Added " + right
      } else if !items.contains(where: { $0.change != .removed }) {
        label = "Removed " + left
      } else if left == right {
        label = "Rebuilt " + left
      } else {
        label = (left.isEmpty ? "∅" : left) + " → " + (right.isEmpty ? "∅" : right)
      }
      return Self(
        id: name, old: old, new: new, delta: delta,
        label: label.trimmingCharacters(in: .whitespaces))
    }.sorted { abs($0.delta) == abs($1.delta) ? $0.id < $1.id : abs($0.delta) > abs($1.delta) }
  }
}
