import Foundation
import Synchronization

/// A read-only view of the profile on the machine that owns it.
public struct NixProfile: Sendable, Hashable {
  let ssh: String?
  let home: Bool

  public init?(_ name: String, machine: Machine) {
    guard let preset = machine.sync?.preset, preset != .custom else { return nil }
    home = preset == .homeManager
    if Deployment.isLocal(name, machine) {
      ssh = nil
    } else {
      guard let destination = machine.ssh else { return nil }
      ssh = destination
    }
  }

  public struct Generations: Sendable {
    public let numbers: [UInt64]
    public let current: UInt64?
    public var target: UInt64 { current ?? numbers[0] }
    public var base: UInt64 { numbers.first { $0 < target } ?? numbers[0] }

    init(_ listing: String) throws {
      let lines = listing.split(separator: "\n")
      let found = Set(lines.dropFirst().compactMap { UInt64($0) })
      guard !found.isEmpty else { throw FleetError("No Nix generations found for this profile.") }
      numbers = found.sorted(by: >)
      current = lines.first.flatMap { UInt64($0) }.flatMap { found.contains($0) ? $0 : nil }
    }
  }

  public func generations(cancel: Cancellation) throws -> Generations {
    let output = try run(
      """
      current=$(readlink "$profile" || echo unknown)
      current=${current##*/}
      current=${current#"${profile##*/}"-}
      echo "${current%-link}"
      for link in "$profile"-[0-9]*-link; do
        [ -L "$link" ] || continue
        number=${link#"$profile"-}
        echo "${number%-link}"
      done
      """, cancel: cancel)
    return try Generations(String(decoding: output, as: UTF8.self))
  }

  public func compare(from: UInt64, to: UInt64, cancel: Cancellation) throws -> NixComparison {
    let data = try run(
      """
      before=$(readlink "$profile-\(from)-link") || { echo "Generation #\(from) is unavailable." >&2; exit 1; }
      after=$(readlink "$profile-\(to)-link") || { echo "Generation #\(to) is unavailable." >&2; exit 1; }
      echo "$before"
      echo "$after"
      exec nix --extra-experimental-features nix-command path-info --recursive --json "$profile-\(from)-link" "$profile-\(to)-link"
      """, cancel: cancel)
    return try NixComparison(data)
  }

  func run(_ body: String, cancel: Cancellation, timeout: TimeInterval = 60) throws -> Data {
    let profile =
      home ? "$HOME/.local/state/nix/profiles/home-manager" : "/nix/var/nix/profiles/system"
    let script = """
      set -e
      export PATH="/run/current-system/sw/bin:/nix/var/nix/profiles/default/bin:$HOME/.nix-profile/bin:$PATH"
      profile="\(profile)"
      \(body)
      """
    let command =
      ssh.map { Remote.ssh($0)(script, Data(), timeout) }
      ?? Command("/bin/sh", ["-c", script], timeout: timeout)
    return try Self.capture(command, cancel: cancel)
  }

  static func capture(_ command: Command, cancel: Cancellation) throws -> Data {
    // Runner retains just the last 2 MiB. A system closure can be much larger.
    let bytes = Mutex(Data())
    let limit = 192 * 1024 * 1024
    let result = try Runner.run(
      command,
      standardOutput: { chunk in
        bytes.withLock { if $0.count <= limit { $0.append(chunk) } }
      }, cancel: cancel)
    _ = try result.checked()
    return try bytes.withLock {
      guard $0.count <= limit else { throw FleetError("Nix returned more than 192 MiB.") }
      return $0
    }
  }
}
