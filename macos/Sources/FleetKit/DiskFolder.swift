/// A folder of a scan on show: its entry, its kind of data, which its entries
/// take unless they name their own, and why it can go, if it can.
public struct DiskFolder: Sendable {
  public var node: DiskNode
  public var category = DiskCategory.other
  public var reclaim: DiskReclaim?
  /// The folder at `path` under `tree`, as far as the path reaches. The disk
  /// itself is of no one kind.
  public init(_ path: [String], in tree: DiskNode) {
    node = tree
    for name in path {
      guard let child = node.children.first(where: { $0.kind == .directory && $0.name == name })
      else { break }
      reclaim = reclaim ?? DiskReclaim.of(child, in: category)
      category = DiskCategory.of(child, in: category)
      node = child
    }
  }
}
