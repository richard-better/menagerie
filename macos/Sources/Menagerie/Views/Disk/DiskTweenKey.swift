/// What matches an entry between two layouts of a disk view: its path from the
/// scan's root, the rest of a folder under the folder's own path.
enum DiskTweenKey {
  static func of(_ path: [String], rest: Bool) -> String {
    (rest ? path + ["\u{0}rest"] : path).joined(separator: "/")
  }
}
