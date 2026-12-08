import Foundation

/// What an agent reports at `/disk`: what fills the disk its disk probe measures.
public struct DiskReport: Decodable, Sendable {
  public struct Progress: Decodable, Sendable {
    public var started: Int64
    public var files, bytes: UInt64
    /// The biggest folders measured so far, a few deep, each one's size
    /// growing until the scan is done. Older agents send none.
    public var tree: DiskNode?
  }
  /// The agent's clock when it answered.
  public var now: Int64
  /// The scan under way, if one is.
  public var scanning: Progress?
  /// The last scan that finished, kept while a new one runs or after one fails.
  public var last: DiskScan?
  /// Why the latest scan failed, if it did.
  public var error: String?
}
public struct DiskScan: Decodable, Sendable {
  /// The directory scanned: the disk's mount point.
  public var root: String
  public var started, finished: Int64
  /// The disk's used and total space when the scan finished.
  public var disk: Usage?
  public var files: UInt64
  /// Entries the scan could not read, such as another user's folders.
  public var unreadable: UInt64
  /// Folders left out on purpose: on macOS, the home folder, when the agent
  /// has no Full Disk Access.
  public var excluded: [String]
  public var tree: DiskNode
  enum CodingKeys: String, CodingKey {
    case root, started, finished, disk, files, unreadable, excluded, tree
  }
  public init(from decoder: any Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    root = try c.decode(String.self, forKey: .root)
    started = try c.decode(Int64.self, forKey: .started)
    finished = try c.decode(Int64.self, forKey: .finished)
    disk = try c.decodeIfPresent(Usage.self, forKey: .disk)
    files = try c.decode(UInt64.self, forKey: .files)
    unreadable = try c.decode(UInt64.self, forKey: .unreadable)
    excluded = try c.decodeIfPresent([String].self, forKey: .excluded) ?? []
    tree = try c.decode(DiskNode.self, forKey: .tree)
  }
}
/// One entry of a scan. A directory holds its biggest entries, biggest first;
/// the rest of it is one `rest` entry. A directory with no children was not
/// broken down.
public struct DiskNode: Decodable, Sendable, Identifiable {
  public enum Kind: String, Decodable, Sendable {
    case directory, file, rest
  }
  public var name: String
  public var bytes: UInt64
  public var kind: Kind
  /// How many entries a `rest` stands for.
  public var count: UInt64
  public var children: [DiskNode]
  /// Unique among its siblings: a directory's entries have distinct names, and
  /// it has at most one rest.
  public var id: String { kind == .rest ? "\u{0}rest" : name }
  enum CodingKeys: String, CodingKey { case name, bytes, kind, count, children }
  public init(from decoder: any Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    name = try c.decode(String.self, forKey: .name)
    bytes = try c.decode(UInt64.self, forKey: .bytes)
    kind = try c.decode(Kind.self, forKey: .kind)
    count = try c.decodeIfPresent(UInt64.self, forKey: .count) ?? 0
    children = try c.decodeIfPresent([DiskNode].self, forKey: .children) ?? []
  }
  public init(
    name: String, bytes: UInt64, kind: Kind, count: UInt64 = 0, children: [DiskNode] = []
  ) {
    self.name = name
    self.bytes = bytes
    self.kind = kind
    self.count = count
    self.children = children
  }
  /// The longest start of `path` that names folders under this one: a new
  /// scan may no longer have a folder an earlier one had.
  public func reachable(_ path: [String]) -> [String] {
    var reached: [String] = []
    var node = self
    for name in path {
      guard let child = node.children.first(where: { $0.kind == .directory && $0.name == name })
      else { break }
      reached.append(name)
      node = child
    }
    return reached
  }
  /// The node at `path`, a list of names from this one down.
  public func descendant(_ path: [String]) -> DiskNode? {
    var node = self
    for name in path {
      guard let child = node.children.first(where: { $0.kind != .rest && $0.name == name })
      else { return nil }
      node = child
    }
    return node
  }
}
public enum DiskClient {
  /// A summary holds 10,000 entries at most; their names stay well under this.
  static let limit = 16 * 1024 * 1024
  /// The agent's last scan of its disk, and the one under way.
  public static func report(agent: String, session: URLSession = .shared) async throws
    -> DiskReport
  {
    try await request(agent, "/disk", method: "GET", session: session)
  }
  /// Starts a scan unless one is under way.
  public static func scan(agent: String, session: URLSession = .shared) async throws
    -> DiskReport
  {
    try await request(agent, "/disk/scan", method: "POST", session: session)
  }
  private static func request(
    _ agent: String, _ path: String, method: String, session: URLSession
  ) async throws -> DiskReport {
    let base = agent.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    do {
      // The agent starts a scan only for a request a web page could not send.
      let (data, _) = try await Poller.get(
        base + path, method: method, headers: ["X-Menagerie-Scan": "1"], limit: limit,
        session: session)
      return try JSONDecoder().decode(DiskReport.self, from: data)
    } catch let error as FleetError where error.status == 404 || error.status == 405 {
      throw FleetError("This machine’s agent is too old to scan its disk. Update menagerie-agent.")
    }
  }
}
