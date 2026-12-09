/// Why a folder's space can be had back, judged from its name and the kind of
/// the folder holding it. The rules come from disktree (MIT,
/// `crates/disktree-core/src/classify.rs`), less those that look at a folder's
/// siblings, which a scan's summary does not keep: `target` counts in code
/// rather than beside `Cargo.toml`.
public enum DiskReclaim: String, Sendable {
  case regenerable, syncHistory, packageStore, buildOutput, reinstallable, sandboxLayers
  case snapshots, trash, temporary
  /// The reason, as the side panel says it.
  public var label: String {
    switch self {
    case .regenerable: "cache"
    case .syncHistory: "old synced versions"
    case .packageStore: "package store"
    case .buildOutput: "build output"
    case .reinstallable: "installed packages"
    case .sandboxLayers: "sandbox layers"
    case .snapshots: "snapshots"
    case .trash: "trash"
    case .temporary: "temporary files"
    }
  }
  /// Whether an entry named `name`, in a folder of kind `parent`, can go.
  public static func of(_ node: DiskNode, in parent: DiskCategory) -> DiskReclaim? {
    guard node.kind == .directory else { return nil }
    switch node.name.lowercased() {
    case ".cache", "cache", "caches", ".ccache", ".sccache", "_cacache", "npm-cache", "v3-cache",
      "inetcache", "d3dscache", "dxcache", "glcache", "ios devicesupport",
      "watchos devicesupport":
      return .regenerable
    case ".stversions": return .syncHistory
    case ".pnpm-store", "pnpm": return .packageStore
    case "__pycache__", ".pytest_cache", ".mypy_cache", ".ruff_cache", ".next", ".turbo",
      ".parcel-cache", "deriveddata":
      return .buildOutput
    case "target" where parent == .code || parent == .agentScratch: return .buildOutput
    case "node_modules": return .reinstallable
    case "layers" where parent == .agentScratch: return .sandboxLayers
    case "snapshots" where parent == .agentScratch: return .snapshots
    case "trash", ".trash", "$recycle.bin": return .trash
    case "tmp", ".tmp", "temp", "crashdumps": return .temporary
    default: return nil
    }
  }
  /// One thing worth a look: a folder that can go, from the scan's root.
  public struct Finding: Sendable, Equatable {
    public var path: [String]
    public var bytes: UInt64
    public var reason: DiskReclaim
  }
  /// Smaller than this is not worth a line.
  static let smallest: UInt64 = 64 * 1024 * 1024
  /// The `limit` biggest folders under `root` that can go, biggest first. Only
  /// the topmost counts, since what is inside one goes with it, so their total
  /// is space that exists once.
  public static func biggest(_ root: DiskNode, limit: Int = 6) -> [Finding] {
    var found: [Finding] = []
    func visit(_ node: DiskNode, _ category: DiskCategory, _ path: [String]) {
      for child in node.children where child.kind == .directory && child.bytes >= smallest {
        let kind = DiskCategory.of(child, in: category)
        if let reason = of(child, in: category) {
          found.append(Finding(path: path + [child.name], bytes: child.bytes, reason: reason))
        } else {
          visit(child, kind, path + [child.name])
        }
      }
    }
    visit(root, .other, [])
    return Array(found.sorted { $0.bytes > $1.bytes }.prefix(limit))
  }
}
