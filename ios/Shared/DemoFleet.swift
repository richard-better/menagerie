import FleetKit
import Foundation

/// A made-up fleet for the demo. The fleet file goes through `Fleet.parse` and
/// every report through the agent protocol's own decoder, so the app runs on
/// the same models it would with real agents.
///
/// The story: `homeserver` is four commits behind, a merged branch among them,
/// and the newest commit adds Radarr, so Radarr is down until a sync builds it;
/// `voyager` is offline.
struct DemoFleet: Sendable {
  /// A commit of the configuration repo. `id` and `parentOIDs` are what the
  /// commit graph's layout reads.
  struct Commit: Sendable {
    var id: String
    var parentOIDs: [String]
    var subject: String
    var date: Date
    var rev: String { id }
  }
  /// One generation of a machine's profile and the commit it was built from.
  struct Build: Sendable {
    var generation: UInt64
    var rev: String
  }
  /// How a machine's agent reports: its load curve and resources.
  struct Profile: Sendable {
    var cpus: Int
    var idle: Double
    var swing: Double
    var phase: Double
    var memory: (used: Double, total: Double)
    var disk: (used: Double, total: Double)
    var celsius: Double
    var battery: Double?
    var os: String
    var osVersion: String
    var uptimeDays: Double
  }

  static let yaml = """
    version: 1
    branch: main
    machines:
      studio:
        role: Workstation
        device: desktop
        agent: http://studio:9184
        ssh: me@studio
        sync: { preset: nix-darwin, repo: ~/src/config }
        services:
          - { name: Grafana, url: "http://studio:3000", health: "http://studio:3000/api/health" }
          - { name: Jellyfin, icon: jellyfin, url: "http://studio:8096" }
      homeserver:
        role: Media server
        device: server
        agent: http://homeserver:9184
        ssh: me@homeserver
        sync: { preset: nixos, repo: ~/src/config }
        services:
          - { name: Jellyfin, icon: jellyfin, url: "http://homeserver:8096", health: "http://homeserver:8096/health" }
          - { name: Sonarr, icon: sonarr, url: "http://homeserver:8989", health: "http://homeserver:8989/ping" }
          - { name: Radarr, icon: radarr, url: "http://homeserver:7878", health: "http://homeserver:7878/ping" }
          - { name: qBittorrent, icon: qbittorrent, url: "http://homeserver:8080" }
      greenhouse:
        role: Smart home
        device: raspberry-pi
        agent: http://greenhouse:9184
        ssh: me@greenhouse
        sync: { preset: nixos, repo: ~/src/config }
        services:
          - { name: Home Assistant, icon: home-assistant, url: "http://greenhouse:8123", health: "http://greenhouse:8123/manifest.json" }
      voyager:
        role: Travel laptop
        device: laptop
        agent: http://voyager:9184
        ssh: me@voyager
        sync: { preset: nix-darwin, repo: ~/src/config }
    """
  // The demo's own fleet file; a parse failure is a bug in the string above.
  // swift-format-ignore: NeverUseForceTry
  static let fleet = try! Fleet.parse(yaml)

  /// The configuration repo's `main`, newest first in topological order, with
  /// two feature branches merged into it.
  static let commits: [Commit] = {
    let history: [(key: String, parents: [String], subject: String, hours: Double)] = [
      ("radarr", ["merge-jellyfin"], "feat(homeserver): add Radarr", 2),
      ("merge-jellyfin", ["inputs-2", "transcode"], "Merge branch 'jellyfin-transcoding'", 5),
      ("transcode", ["vaapi"], "fix(jellyfin): enable hardware transcoding", 6),
      ("vaapi", ["sensors"], "feat(jellyfin): add the VA-API driver", 26),
      ("inputs-2", ["sensors"], "chore: update flake inputs", 30),
      ("sensors", ["merge-grafana"], "feat(greenhouse): soil sensors", 72),
      ("merge-grafana", ["port", "dashboards"], "Merge branch 'grafana'", 98),
      ("dashboards", ["grafana"], "feat(studio): Grafana dashboards", 100),
      ("grafana", ["assistant"], "feat(studio): add Grafana", 120),
      ("port", ["assistant"], "fix(homeserver): open Jellyfin on the tailnet", 140),
      ("assistant", ["inputs-1"], "feat(greenhouse): add Home Assistant", 216),
      ("inputs-1", ["homeserver"], "chore: update flake inputs", 290),
      ("homeserver", ["start"], "feat: add homeserver", 480),
      ("start", [], "Start the fleet configuration", 960),
    ]
    let now = Date.now
    return history.map { entry in
      Commit(
        id: rev(entry.key), parentOIDs: entry.parents.map(rev), subject: entry.subject,
        date: now.addingTimeInterval(-entry.hours * 3600))
    }
  }()
  /// The branch's tip.
  static var tip: String { commits[0].rev }
  /// A stable commit hash for a demo commit's name.
  static func rev(_ key: String) -> String {
    var x = key.utf8.reduce(UInt64(14_695_981_039_346_656_037)) {
      ($0 ^ UInt64($1)) &* 1_099_511_628_211
    }
    return String(
      (0..<40).map { _ in
        x = x &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Array("0123456789abcdef")[Int(x >> 60)]
      })
  }
  /// The commits reachable from `rev`, including it.
  static func ancestors(of rev: String) -> Set<String> {
    let parents = Dictionary(uniqueKeysWithValues: commits.map { ($0.rev, $0.parentOIDs) })
    var seen: Set<String> = []
    var stack = [rev]
    while let next = stack.popLast() {
      guard seen.insert(next).inserted else { continue }
      stack.append(contentsOf: parents[next] ?? [])
    }
    return seen
  }
  /// The commits on the branch that a machine at `rev` was not built from.
  static func missing(from rev: String) -> Set<String> {
    ancestors(of: tip).subtracting(ancestors(of: rev))
  }

  static let profiles: [String: Profile] = [
    "studio": Profile(
      cpus: 8, idle: 0.6, swing: 2.4, phase: 0.1, memory: (12, 32), disk: (197.6, 549.8),
      celsius: 43, os: "macos", osVersion: "27.2", uptimeDays: 3.2),
    "homeserver": Profile(
      cpus: 4, idle: 0.7, swing: 1.9, phase: 0.55, memory: (9.8, 16), disk: (3410, 4000),
      celsius: 58, os: "nixos", osVersion: "26.05", uptimeDays: 41.5),
    "greenhouse": Profile(
      cpus: 4, idle: 0.2, swing: 0.5, phase: 0.3, memory: (1.4, 8), disk: (12.3, 64),
      celsius: 51, os: "nixos", osVersion: "26.05", uptimeDays: 12.1),
    "voyager": Profile(
      cpus: 12, idle: 0.8, swing: 2.0, phase: 0.8, memory: (9.6, 24), disk: (412, 1000),
      celsius: 39, battery: 64, os: "macos", osVersion: "27.2", uptimeDays: 1.4),
  ]
  /// When `voyager` last reported.
  static let voyagerLastSeen: TimeInterval = 3 * 3600 + 12 * 60

  var generations: [String: [Build]] = [
    "studio": [
      Build(generation: 38, rev: rev("assistant")),
      Build(generation: 39, rev: rev("merge-grafana")),
      Build(generation: 40, rev: rev("sensors")), Build(generation: 41, rev: rev("radarr")),
    ],
    "homeserver": [
      Build(generation: 11, rev: rev("assistant")), Build(generation: 12, rev: rev("port")),
      Build(generation: 13, rev: rev("inputs-2")),
    ],
    "greenhouse": [
      Build(generation: 5, rev: rev("assistant")), Build(generation: 6, rev: rev("sensors")),
      Build(generation: 7, rev: rev("radarr")),
    ],
    "voyager": [
      Build(generation: 20, rev: rev("merge-grafana")), Build(generation: 21, rev: rev("inputs-2")),
    ],
  ]
  var running: [String: UInt64] = ["studio": 41, "homeserver": 13, "greenhouse": 7, "voyager": 21]

  func build(_ name: String) -> Build? {
    generations[name]?.first { $0.generation == running[name] }
  }
  /// Builds `rev` as a new generation and switches to it.
  mutating func switchTo(_ name: String, rev: String) {
    let next = (generations[name]?.map(\.generation).max() ?? 0) + 1
    generations[name, default: []].append(Build(generation: next, rev: rev))
    running[name] = next
  }
  /// Makes an existing generation current again.
  mutating func rollBack(_ name: String, to generation: UInt64) {
    running[name] = generation
  }

  func snapshot(at now: Date = .now) -> FleetSnapshot {
    var reports: [String: LiveReport] = [:]
    for name in Self.fleet.order {
      let seen = name == "voyager" ? now.addingTimeInterval(-Self.voyagerLastSeen) : now
      reports[name] = LiveReport(
        report: report(name, at: seen), received: seen, readings: Self.readings[name])
    }
    var drift: [String: Counts] = [:]
    for commit in Self.commits {
      drift[commit.rev] = Counts(ahead: 0, behind: Self.missing(from: commit.rev).count)
    }
    let radarrUp =
      build("homeserver").map { !Self.missing(from: $0.rev).contains(Self.rev("radarr")) } ?? false
    let health = [
      "studio/0": "up · 12 ms",
      "homeserver/0": "up · 8 ms",
      "homeserver/1": "up · 15 ms",
      "homeserver/2": radarrUp ? "up · 11 ms" : "down · connection refused",
      "greenhouse/0": "up · 21 ms",
    ]
    return FleetSnapshot(
      fleet: Self.fleet, reports: reports, drift: drift, health: health,
      subjects: Dictionary(uniqueKeysWithValues: Self.commits.map { ($0.rev, $0.subject) }),
      taken: now)
  }

  /// What scripts of the owner's left on the machines, as `/readings` has it.
  private static let readings: [String: CustomReadings] = [
    "homeserver": """
    {"version": 1, "readings": [
      {"id": "backup", "age_ms": 25000000, "max_age_s": 93600, "problem": null, "rows": [
        {"label": "Photo backup", "value": "412 GB", "state": "ok"}]},
      {"id": "certificate", "age_ms": 60000, "max_age_s": 93600, "problem": null, "rows": [
        {"label": "Certificate", "value": "4 days left", "state": "attention"}]}]}
    """
  ].compactMapValues { try? CustomReadings.decode(Data($0.utf8)) }

  /// The machine's `/status` at `date`, as its agent would serve it.
  private func report(_ name: String, at date: Date) -> AgentStatus? {
    guard let profile = Self.profiles[name], let build = build(name) else { return nil }
    let now = Int64(date.timeIntervalSince1970 * 1000)
    let seconds = date.timeIntervalSince1970
    let gb = 1_000_000_000.0
    func probe(_ value: Any?, every: Int = 5) -> [String: Any] {
      ["value": value ?? NSNull(), "at": now, "every_s": every]
    }
    let current = load(profile, at: seconds)
    let history = (0..<1440).map { minute -> [String: Any] in
      let at = seconds - Double(1439 - minute) * 60
      return ["at": Int64(at * 1000), "value": load(profile, at: at)]
    }
    let json: [String: Any] = [
      "version": 1, "host": name,
      "agent": ["version": "0.1.0", "now": now],
      "probes": [
        "load": probe([
          "one": current, "five": load(profile, at: seconds - 300),
          "fifteen": load(profile, at: seconds - 900), "cpus": profile.cpus,
        ]),
        "memory": probe([
          "used_bytes": Int64(profile.memory.used * gb),
          "total_bytes": Int64(profile.memory.total * gb),
        ]),
        "disk": probe(
          [
            "used_bytes": Int64(profile.disk.used * gb),
            "total_bytes": Int64(profile.disk.total * gb),
          ], every: 60),
        "battery": probe(
          profile.battery.map { ["percent": $0, "charging": false] as [String: Any] }, every: 60),
        "temperature": probe(["celsius": profile.celsius + 4 * sin(seconds / 600)]),
        "revision": probe(
          [
            "rev": build.rev, "dirty": false, "generation": build.generation,
            "source": profile.os == "macos" ? "darwin" : "nixos",
            "generations": (generations[name] ?? []).map {
              ["number": $0.generation, "rev": $0.rev, "dirty": false]
            },
          ], every: 30),
        "system": probe(
          [
            "os": profile.os, "os_version": profile.osVersion,
            "uptime_s": Int(profile.uptimeDays * 86400),
          ], every: 60),
      ],
      "load_history": history,
    ]
    guard let data = try? JSONSerialization.data(withJSONObject: json) else { return nil }
    return try? JSONDecoder().decode(AgentStatus.self, from: data)
  }

  /// A day of load with a few busy spells and some minute-to-minute noise, the
  /// same for the same moment so the history does not shift between reports.
  private func load(_ profile: Profile, at seconds: Double) -> Double {
    let wave = max(0, sin((seconds / 86400 * 5 + profile.phase) * 2 * .pi))
    var x = UInt64(max(0, seconds / 60)) &* 0x9E37_79B9_7F4A_7C15
    x ^= x >> 29
    x = x &* 0xBF58_476D_1CE4_E5B9
    x ^= x >> 32
    let noise = Double(x % 1000) / 1000
    return profile.idle * (0.7 + 0.6 * noise) + profile.swing * wave * wave
  }
}
