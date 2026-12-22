import FleetKit
import Foundation

/// The output a rebuild prints, written to read like the real thing: the
/// remote script's fetch and fast-forward, then the preset's switch. Each line
/// comes with how long to wait before printing it.
enum DemoLog {
  static func lines(
    for action: RebuildAction, machine name: String, preset: SyncConfiguration.Preset,
    from: DemoFleet.Commit?, to: DemoFleet.Commit?, generation: UInt64
  ) -> [(delay: Double, text: String)] {
    var out: [(Double, String)] = []
    func say(_ text: String, after delay: Double = 0.12) { out.append((delay, text)) }
    let system = preset == .nixDarwin ? "darwin-system" : "nixos-system-\(name)"
    switch action {
    case .rollback(let target):
      say("▸ Switch \(name) back to generation \(target)", after: 0.3)
      say("switching profile from version \(generation) to \(target)", after: 0.8)
      say("activating the configuration...", after: 0.6)
      say("setting up /etc...")
      say("reloading user units for me...", after: 0.4)
      say("restarting the following units: jellyfin.service", after: 0.5)
      say("Done. \(name) runs generation \(target).", after: 0.4)
      return out
    case .sync, .build:
      break
    }
    let short = { (commit: DemoFleet.Commit?) in String(commit?.rev.prefix(7) ?? "") }
    let label =
      if case .build = action { "Build and switch \(name) to \(short(to))" } else {
        "Pull and switch \(name)"
      }
    say("▸ " + label, after: 0.3)
    say("From github.com:me/config", after: 0.9)
    say(" * branch            main       -> FETCH_HEAD")
    if from?.rev == to?.rev {
      say("Already up to date.")
    } else {
      say("Updating \(short(from))..\(short(to))", after: 0.2)
      say("Fast-forward")
      say(" hosts/\(name)/default.nix | 18 ++++++++++++++++--")
      say(" modules/media.nix          |  4 +++-")
      say(" 2 files changed, 20 insertions(+), 2 deletions(-)")
    }
    say("building the system configuration...", after: 0.5)
    say("these 4 derivations will be built:", after: 1.0)
    for drv in ["radarr-5.14.0", "unit-radarr.service", "etc", system + "-26.05"] {
      say("  /nix/store/\(storeHash(drv))-\(drv).drv")
    }
    // Nix's own events from here, as a real rebuild logs them, for the trace.
    var id = 1
    func nix(_ type: Int, _ text: String, _ path: String, for seconds: Double) {
      id += 1
      let start: [String: Any] = [
        "action": "start", "id": id, "level": 3, "parent": 1, "type": type, "text": text,
        "fields": [path, "https://cache.nixos.org"],
      ]
      event(start, after: 0.1)
      event(["action": "stop", "id": id], after: seconds)
    }
    func event(_ event: [String: Any], after delay: Double) {
      guard let json = try? JSONSerialization.data(withJSONObject: event) else { return }
      say("@nix " + String(decoding: json, as: UTF8.self), after: delay)
    }
    event(
      ["action": "start", "id": 1, "level": 3, "parent": 0, "type": 102, "text": ""], after: 0.1)
    for name in ["dotnet-runtime-8.0.11", "sqlite-3.47.0", "radarr-5.14.0"] {
      let path = "/nix/store/\(storeHash(name))-\(name)"
      nix(108, "copying path '\(path)' from 'https://cache.nixos.org'", path, for: 0.45)
    }
    for (drv, seconds) in [("unit-radarr.service", 0.4), ("etc", 0.6), (system + "-26.05", 1.4)] {
      let path = "/nix/store/\(storeHash(drv))-\(drv).drv"
      nix(105, "building '\(path)'", path, for: seconds)
    }
    event(["action": "stop", "id": 1], after: 0.1)
    say("activating the configuration...", after: 0.9)
    say("setting up /etc...", after: 0.3)
    say("reloading user units for me...", after: 0.4)
    say("restarting the following units: jellyfin.service", after: 0.5)
    say("starting the following units: radarr.service", after: 0.3)
    say("Done. \(name) runs generation \(generation + 1).", after: 0.5)
    return out
  }
  /// A stable, store-path-looking hash for a name.
  private static func storeHash(_ name: String) -> String {
    let alphabet = Array("0123456789abcdfghijklmnpqrsvwxyz")
    var x = name.utf8.reduce(UInt64(1_469_598_103_934_665_603)) {
      ($0 ^ UInt64($1)) &* 1_099_511_628_211
    }
    return String(
      (0..<32).map { _ in
        x = x &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return alphabet[Int(x >> 59)]
      })
  }
}
