import FleetKit
import Foundation

/// The demo's disk scans: a made-up tree for each machine, sized to its disk,
/// served as its agent's `/disk` would serve it. A scan takes a few seconds,
/// its folders growing at their own pace, as a real one's do.
enum DemoDisk {
  /// How long a scan runs.
  static let duration: TimeInterval = 8

  /// `name`'s `/disk` at `now`, for a scan started at `started`, if one was.
  static func report(_ name: String, started: Date?, now: Date = .now) throws -> DiskReport {
    var json: [String: Any] = ["now": millis(now), "scanning": NSNull(), "last": NSNull()]
    if let started, let profile = DemoFleet.profiles[name] {
      let tree = tree(for: name, used: profile.disk.used * 1e9)
      let done = min(now.timeIntervalSince(started) / duration, 1)
      if done < 1 {
        let (grown, bytes) = grow(tree, done, depth: 3)
        json["scanning"] = [
          "started": millis(started), "files": UInt64(Double(files(tree)) * done),
          "bytes": bytes, "tree": grown,
        ]
      } else {
        json["last"] = [
          "root": "/", "started": millis(started),
          "finished": millis(started.addingTimeInterval(duration)),
          "disk": [
            "used_bytes": UInt64(profile.disk.used * 1e9),
            "total_bytes": UInt64(profile.disk.total * 1e9),
          ],
          "files": files(tree), "unreadable": 0, "tree": tree.json,
        ]
      }
    }
    let data = try JSONSerialization.data(withJSONObject: json)
    return try JSONDecoder().decode(DiskReport.self, from: data)
  }

  private static func millis(_ date: Date) -> Int64 { Int64(date.timeIntervalSince1970 * 1000) }

  /// An entry of a made-up tree, its sizes in GB until it is scaled.
  struct Entry {
    var name: String
    var bytes: Double
    var kind: DiskNode.Kind
    var count = 0
    var children: [Entry] = []
    var json: [String: Any] {
      var json: [String: Any] = ["name": name, "bytes": UInt64(bytes), "kind": kind.rawValue]
      if kind == .rest { json["count"] = count }
      if !children.isEmpty { json["children"] = children.map(\.json) }
      return json
    }
    func scaled(by factor: Double) -> Entry {
      var entry = self
      entry.bytes *= factor
      entry.children = children.map { $0.scaled(by: factor) }
      return entry
    }
  }
  private static func dir(_ name: String, _ children: [Entry]) -> Entry {
    Entry(
      name: name, bytes: children.reduce(0) { $0 + $1.bytes }, kind: .directory,
      children: children.filter { $0.kind != .rest }.sorted { $0.bytes > $1.bytes }
        + children.filter { $0.kind == .rest })
  }
  private static func dir(_ name: String, _ gb: Double) -> Entry {
    Entry(name: name, bytes: gb, kind: .directory)
  }
  private static func file(_ name: String, _ gb: Double) -> Entry {
    Entry(name: name, bytes: gb, kind: .file)
  }
  private static func rest(_ gb: Double, _ count: Int) -> Entry {
    Entry(name: "", bytes: gb, kind: .rest, count: count)
  }

  /// `name`'s tree, scaled so it fills `used` bytes.
  static func tree(for name: String, used: Double) -> Entry {
    let tree =
      switch name {
      case "homeserver": mediaServer
      case "greenhouse": smallServer
      default: mac
      }
    return tree.scaled(by: used / tree.bytes)
  }
  /// About how many files a tree holds: a made-up density.
  private static func files(_ tree: Entry) -> UInt64 {
    UInt64(tree.bytes / 1e9 * 9_000)
  }

  /// `entry` partway through a scan, `done` from 0 to 1, as the agent sends it:
  /// `depth` levels deep, each folder grown by its own pace. Returns its JSON
  /// and its size so far.
  private static func grow(_ entry: Entry, _ done: Double, depth: Int) -> ([String: Any], UInt64) {
    guard depth > 0, !entry.children.isEmpty else {
      let pace = 1 + Double(entry.name.utf8.reduce(0) { ($0 &* 31 &+ Int($1)) % 97 }) / 60
      let bytes = UInt64(entry.bytes * min(done * pace, 1))
      var json = entry.json
      json["bytes"] = bytes
      json["children"] = nil
      return (json, bytes)
    }
    let grown = zip(entry.children, entry.children.map { grow($0, done, depth: depth - 1) })
      .filter { $0.1.1 > 0 }
    let children =
      grown.filter { $0.0.kind != .rest }.map(\.1).sorted { $0.1 > $1.1 }
      + grown.filter { $0.0.kind == .rest }.map(\.1)
    let bytes = children.reduce(0) { $0 + $1.1 }
    var json = entry.json
    json["bytes"] = bytes
    json["children"] = children.map(\.0)
    return (json, bytes)
  }

  /// A Mac: a home folder of code, photos and caches, apps, Nix and the system.
  private static let mac = dir(
    "/",
    [
      dir(
        "Users",
        [
          dir(
            "me",
            [
              dir(
                "src",
                [
                  dir(
                    "menagerie",
                    [dir("target", 7.4), dir(".git", 0.9), dir("macos", 0.4), rest(0.2, 41)]),
                  dir(
                    "website",
                    [
                      dir("node_modules", 1.6), dir(".next", 0.7), dir(".git", 0.3),
                      rest(0.1, 28),
                    ]),
                  dir("config", [dir(".git", 0.2), rest(0.05, 63)]),
                  dir("experiments", [dir("node_modules", 2.2), dir("target", 3.1)]),
                  rest(1.2, 37),
                ]),
              dir(
                "Library",
                [
                  dir(
                    "Developer",
                    [
                      dir("Xcode", [dir("DerivedData", 14.2), dir("iOS DeviceSupport", 6.3)]),
                      dir("CoreSimulator", 18.5),
                    ]),
                  dir(
                    "Caches",
                    [
                      dir("com.apple.dt.Xcode", 3.4), dir("Homebrew", 2.1),
                      dir("com.spotify.client", 1.3), rest(2.6, 212),
                    ]),
                  dir("Mobile Documents", 6.2), dir("Containers", 7.1),
                  dir("Application Support", 5.4), rest(2.3, 48),
                ]),
              dir("Pictures", [dir("Photos Library.photoslibrary", 38.6), rest(1.1, 220)]),
              dir("Movies", [file("Trip to Iceland.mov", 8.2), rest(3.4, 17)]),
              dir(
                "Downloads",
                [file("Xcode_27.2.xip", 4.1), file("ubuntu-26.04.iso", 3.2), rest(1.8, 140)]),
              dir("Documents", 4.3),
              dir(".cache", 3.6),
              dir(".rustup", 3.1), dir(".cargo", 2.6),
              dir(".Trash", 1.9),
              rest(0.8, 54),
            ]),
          rest(0.2, 3),
        ]),
      dir(
        "Applications",
        [
          file("Xcode.app", 12.4), file("Docker.app", 2.1), file("Logic Pro.app", 1.9),
          rest(3.6, 61),
        ]),
      dir("nix", [dir("store", 31.2), dir("var", 0.4)]),
      dir("System", 16.4),
      dir("Library", 8.2),
      dir("private", [dir("var", [dir("vm", 6.1), dir("folders", 2.3), rest(0.6, 30)])]),
      dir("opt", [dir("homebrew", 4.6)]),
      rest(0.3, 18),
    ])

  /// A NixOS media server: films and shows, their downloads, and the services'
  /// own data.
  private static let mediaServer = dir(
    "/",
    [
      dir(
        "srv",
        [
          dir(
            "media",
            [
              dir("Movies", 1800), dir("TV", 1120), dir("Music", 118), rest(4, 30),
            ]),
          dir("downloads", [dir("incomplete", 62), dir("complete", 84)]),
        ]),
      dir(
        "var",
        [
          dir(
            "lib",
            [
              dir("jellyfin", [dir("metadata", 28), dir("transcodes", 12), rest(1.2, 18)]),
              dir("docker", 46), dir("sonarr", 2.1), dir("radarr", 1.8), rest(1.4, 40),
            ]),
          dir("cache", 6.2), dir("log", 2.4), rest(0.3, 22),
        ]),
      dir("nix", [dir("store", 58)]),
      dir("home", [dir("me", [dir(".cache", 3.8), dir("src", 6.4), rest(0.9, 31)])]),
      dir("tmp", 2.6),
      rest(1.1, 19),
    ])

  /// A Raspberry Pi running Home Assistant.
  private static let smallServer = dir(
    "/",
    [
      dir("nix", [dir("store", 7.6)]),
      dir(
        "var",
        [
          dir("lib", [dir("hass", [dir("backups", 1.2), file("home-assistant_v2.db", 0.6)])]),
          dir("log", 0.5), rest(0.2, 20),
        ]),
      dir("home", [dir("me", [dir(".cache", 0.4), rest(0.3, 25)])]),
      dir("boot", 0.2),
      rest(0.3, 14),
    ])
}
