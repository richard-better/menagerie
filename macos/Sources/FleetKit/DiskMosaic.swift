import CoreGraphics

/// A folder's treemap a few levels deep, as disktree draws it (MIT,
/// `crates/disktree-core/src/treemap.rs`): each folder with room keeps a band
/// at its top for its name and lays its own entries out below it, and a wider
/// gap between the first level's tiles lets the structure read before the
/// detail.
public enum DiskMosaic {
  public struct Options: Sendable {
    /// Levels drawn at once; 1 draws only the folder's entries.
    public var depth = 4
    /// Inset of every tile below the first level, and of the first level's.
    public var padding: CGFloat = 1
    public var outerPadding: CGFloat = 3
    /// Tiles smaller than this are left out: they can be neither read nor hit.
    public var smallest: CGFloat = 5
    /// The band a first-level folder keeps for its name, and a deeper one's.
    public var header: CGFloat = 20
    public var innerHeader: CGFloat = 15
    public init() {}
  }
  public struct Tile: Sendable {
    /// Names from the folder on show down to this entry; a rest entry has its
    /// folder's path.
    public var path: [String]
    public var node: DiskNode
    public var rect: CGRect
    /// 0 for the folder's own entries.
    public var depth: Int
    /// The band holding its name, for a folder drawn open.
    public var header: CGRect?
    public var category: DiskCategory
    /// Why it can go, its own reason or a folder's above it.
    public var reclaim: DiskReclaim?
    /// A folder the scan broke down, which can be opened.
    public var opens: Bool { node.kind == .directory && !node.children.isEmpty }
  }
  /// The tiles of `node`'s entries in `rect`, each folder before its entries.
  public static func layout(
    _ node: DiskNode, category: DiskCategory, reclaim: DiskReclaim? = nil, in rect: CGRect,
    options: Options = Options()
  ) -> [Tile] {
    var tiles: [Tile] = []
    place(node, [], category, reclaim, rect, 0, options, &tiles)
    return tiles
  }
  /// The deepest tile at `point`.
  public static func tile(at point: CGPoint, in tiles: [Tile]) -> Tile? {
    tiles.last { $0.rect.contains(point) }
  }
  private static func place(
    _ node: DiskNode, _ path: [String], _ category: DiskCategory, _ reclaim: DiskReclaim?,
    _ area: CGRect, _ depth: Int, _ options: Options, _ tiles: inout [Tile]
  ) {
    let frames = Treemap.layout(node.children.map { Double($0.bytes) }, in: area)
    let inset = depth == 0 ? options.outerPadding : options.padding
    for (child, frame) in zip(node.children, frames) {
      let rect = frame.insetBy(dx: inset, dy: inset)
      guard rect.width >= options.smallest, rect.height >= options.smallest else { continue }
      let kind = DiskCategory.of(child, in: category)
      let reason = reclaim ?? DiskReclaim.of(child, in: category)
      let childPath = child.kind == .rest ? path : path + [child.name]
      let height = depth == 0 ? options.header : options.innerHeader
      let opens =
        child.kind == .directory && !child.children.isEmpty && depth + 1 < options.depth
        && rect.width >= 44 && rect.height - height >= options.smallest * 3
      let header =
        opens ? CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: height) : nil
      tiles.append(
        Tile(
          path: childPath, node: child, rect: rect, depth: depth, header: header, category: kind,
          reclaim: reason))
      if let header {
        let body = CGRect(
          x: rect.minX, y: header.maxY, width: rect.width, height: rect.maxY - header.maxY)
        place(child, childPath, kind, reason, body, depth + 1, options, &tiles)
      }
    }
  }
}
