import Foundation

public struct FlakeLock: Sendable {
  public struct Input: Identifiable, Sendable, Equatable {
    public let id: String
    public let repository: String?
    public var owner: String? { repository?.split(separator: "/").first.map { $0.lowercased() } }
    public let source: String
    public let ref: String?
    public let revision: String?
    public let date: Date?
    public let pinned: Bool
    public let follows: Bool
    public var version: String {
      if pinned, let ref { return ref }
      return revision.map { String($0.prefix(8)) } ?? ref ?? "Local"
    }
    public var canUpdate: Bool { !pinned && !follows }
    public func compare(to head: String) -> URL? {
      guard let repository, let revision, Self.isSHA(revision), Self.isSHA(head) else { return nil }
      return URL(string: "https://github.com/\(repository)/compare/\(revision)...\(head)")
    }
    static func isSHA(_ value: String) -> Bool {
      value.count == 40 && value.allSatisfy(\.isHexDigit)
    }
  }

  public let inputs: [Input]
  let text: String
  let nodes: [String: String]

  public static func read(_ repo: String) throws -> Self {
    guard let text = Commit.smallText(repo: repo, path: "flake.lock", limit: 2_097_152) else {
      throw FleetError(
        "Couldn’t read flake.lock in \(repo). Choose a checkout with a regular lockfile up to 2 MB."
      )
    }
    return try Self(text)
  }

  init(_ text: String) throws {
    typealias Object = [String: Any]
    guard let file = try JSONSerialization.jsonObject(with: Data(text.utf8)) as? Object,
      let nodes = file["nodes"] as? [String: Object], let root = file["root"] as? String,
      let rootNode = nodes[root], rootNode["inputs"] == nil || rootNode["inputs"] is Object
    else { throw FleetError("Invalid flake.lock structure.") }
    let direct = rootNode["inputs"] as? Object ?? [:]
    self.text = text
    self.nodes = try nodes.mapValues {
      String(
        decoding: try JSONSerialization.data(withJSONObject: $0, options: [.sortedKeys]),
        as: UTF8.self)
    }
    inputs = try direct.keys.sorted().map { name in
      if let path = direct[name] as? [String] {
        return Input(
          id: name, repository: nil, source: "Follows " + path.joined(separator: "/"), ref: nil,
          revision: nil, date: nil, pinned: false, follows: true)
      }
      guard let key = direct[name] as? String, let node = nodes[key],
        let locked = node["locked"] as? Object
      else { throw FleetError("Missing lock for \(name).") }
      let original = node["original"] as? Object ?? [:]
      let ref = original["ref"] as? String
      let type = locked["type"] as? String ?? "Nix"
      let revision = locked["rev"] as? String
      let url = (locked["url"] as? String).flatMap(URL.init(string:))
      var repo: String?
      if type == "github", locked["host"] == nil || locked["host"] as? String == "github.com",
        let owner = locked["owner"] as? String, let project = locked["repo"] as? String
      {
        repo = owner + "/" + project
      } else if type == "git", let url, url.host == "github.com" {
        repo = String(url.deletingPathExtension().path.dropFirst())
        if url.pathExtension != "git" { repo = String(url.path.dropFirst()) }
      }
      if repo?.wholeMatch(of: /[A-Za-z0-9_-]+\/[A-Za-z0-9_.-]+/) == nil
        || repo?.hasSuffix("/..") == true || repo?.hasSuffix("/.") == true
      {
        repo = nil
      }
      let pinned =
        original["rev"] != nil || ref?.wholeMatch(of: /v?[0-9]+\.[0-9]+\.[0-9]+([-+].*)?/) != nil
        || ref?.hasPrefix("refs/tags/") == true
      return Input(
        id: name, repository: repo, source: repo ?? url?.host ?? type,
        ref: ref, revision: revision,
        date: (locked["lastModified"] as? Double).map(Date.init(timeIntervalSince1970:)),
        pinned: pinned, follows: false)
    }
  }
}

func flakeTool(_ name: String) -> String? {
  let directories = [
    "/run/current-system/sw/bin", "/etc/profiles/per-user/\(NSUserName())/bin",
    "/nix/var/nix/profiles/default/bin", NSHomeDirectory() + "/.nix-profile/bin",
    "/opt/homebrew/bin", "/usr/local/bin",
  ]
  return directories.map { $0 + "/" + name }.first(where: FileManager.default.isExecutableFile)
}
