import CoreGraphics

/// A folder as rings around its total, after DaisyDisk: each ring one level
/// deeper, each entry an arc whose sweep is its share of the folder, set
/// within the arc of the folder holding it.
public enum DiskRings {
  public struct Arc: Sendable {
    /// Names from the folder on show down to this entry; a rest entry has its
    /// folder's path.
    public var path: [String]
    public var node: DiskNode
    /// 0 for the folder's own entries, the innermost ring.
    public var depth: Int
    /// Where the arc starts and ends, as fractions of a turn clockwise from the
    /// top.
    public var start, end: Double
    public var category: DiskCategory
    public var reclaim: DiskReclaim?
    public var opens: Bool { node.kind == .directory && !node.children.isEmpty }
  }
  /// The arcs of `node`'s entries, `depth` rings deep, each folder before its
  /// entries. Arcs narrower than `smallest` of a turn are left out, with what
  /// is inside them.
  public static func layout(
    _ node: DiskNode, category: DiskCategory, reclaim: DiskReclaim? = nil, depth: Int = 5,
    smallest: Double = 0.002
  ) -> [Arc] {
    var arcs: [Arc] = []
    func place(
      _ node: DiskNode, _ path: [String], _ category: DiskCategory, _ reclaim: DiskReclaim?,
      _ start: Double, _ end: Double, _ ring: Int
    ) {
      let total = Double(node.children.reduce(0) { $0 + $1.bytes })
      guard ring < depth, total > 0 else { return }
      // A folder's entries may fall short of it when the scan kept no rest
      // entry; they fill its arc in proportion all the same.
      let scale = (end - start) / max(total, Double(node.bytes))
      var at = start
      for child in node.children {
        let sweep = Double(child.bytes) * scale
        defer { at += sweep }
        guard sweep >= smallest else { continue }
        let kind = DiskCategory.of(child, in: category)
        let reason = reclaim ?? DiskReclaim.of(child, in: category)
        let childPath = child.kind == .rest ? path : path + [child.name]
        arcs.append(
          Arc(
            path: childPath, node: child, depth: ring, start: at, end: at + sweep,
            category: kind, reclaim: reason))
        if child.kind == .directory {
          place(child, childPath, kind, reason, at, at + sweep, ring + 1)
        }
      }
    }
    place(node, [], category, reclaim, 0, 1, 0)
    return arcs
  }
  /// The arc at `turn` (a fraction of a turn clockwise from the top) in ring
  /// `ring`.
  public static func arc(ring: Int, turn: Double, in arcs: [Arc]) -> Arc? {
    arcs.first { $0.depth == ring && $0.start <= turn && turn < $0.end }
  }
}
