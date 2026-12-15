import Foundation

public struct FlakeUpdate: Sendable, Identifiable {
  public let id = UUID()
  public let repo: String
  public let branch: String
  public let names: [String]
  public let changes: [String]
  public let patch: String
  private let original: FlakeLock
  private let proposed: FlakeLock
  private let head: String

  private static func validate(_ repo: String, _ branch: String, _ lock: FlakeLock) throws -> String
  {
    guard
      try URL(fileURLWithPath: Commit.worktreeRoot(repo)).resolvingSymlinksInPath().path
        == URL(fileURLWithPath: repo).resolvingSymlinksInPath().path,
      try Runner.git(repo, ["symbolic-ref", "--quiet", "HEAD"]) == "refs/heads/\(branch)\n"
    else { throw FleetError("Open the root of your checkout on \(branch) to update inputs.") }
    guard try Runner.git(repo, ["status", "--porcelain", "--", "flake.lock", "flake.nix"]).isEmpty,
      try Runner.git(repo, ["show", "HEAD:flake.lock"]).utf8.elementsEqual(lock.text.utf8),
      try FlakeLock.read(repo).text.utf8.elementsEqual(lock.text.utf8),
      Commit.smallText(repo: repo, path: "flake.nix", limit: 4_194_304) != nil
    else {
      throw FleetError(
        "The flake changed. Save or commit local flake edits and refresh before updating.")
    }
    return try Runner.git(repo, ["rev-parse", "HEAD"]).trimmingCharacters(
      in: .whitespacesAndNewlines)
  }

  public static func prepare(
    repo: String, branch: String, lock: FlakeLock, names: [String], cancel: Cancellation
  ) throws -> Self {
    guard !names.isEmpty,
      names.allSatisfy({ name in
        name.wholeMatch(of: /[a-zA-Z_][a-zA-Z0-9_'-]*/) != nil
          && lock.inputs.contains { $0.id == name && $0.canUpdate }
      })
    else { throw FleetError("Choose valid, unpinned inputs.") }
    guard let nix = flakeTool("nix") else {
      throw FleetError("Install Nix to update flake inputs.")
    }
    let head = try validate(repo, branch, lock)
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(
      at: dir, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    defer { try? FileManager.default.removeItem(at: dir) }
    let output = dir.appendingPathComponent("flake.lock")
    try lock.text.write(to: dir.appendingPathComponent("before"), atomically: true, encoding: .utf8)
    let source = URL(fileURLWithPath: repo).resolvingSymlinksInPath().absoluteString
    _ = try Runner.run(
      Command(
        nix,
        [
          "flake", "update", "--flake", "git+" + source + "?rev=" + head, "--output-lock-file",
          output.path, "--no-accept-flake-config",
        ] + names, directory: repo, timeout: 600), cancel: cancel
    ).checked()
    guard FileManager.default.fileExists(atPath: output.path) else {
      throw FleetError("Nix found no changes for these inputs.")
    }
    let proposed = try FlakeLock.read(dir.path)
    for input in lock.inputs where input.pinned {
      guard proposed.inputs.contains(input) else {
        throw FleetError("Nix would change a pinned input. Check flake.nix and flake.lock first.")
      }
    }
    let changes = Set(lock.nodes.keys).union(proposed.nodes.keys).filter {
      lock.nodes[$0] != proposed.nodes[$0]
    }.sorted()
    guard !changes.isEmpty else { throw FleetError("Nix found no changes for these inputs.") }
    let diff = try Runner.run(
      Command("/usr/bin/diff", ["-u", "before", "flake.lock"], directory: dir.path))
    guard diff.status == 1, diff.output.hasPrefix("--- before") else {
      throw FleetError("Couldn’t display the complete lockfile diff.")
    }
    return Self(
      repo: repo, branch: branch, names: names, changes: changes,
      patch: diff.output.components(separatedBy: "\n").dropFirst(2).joined(separator: "\n"),
      original: lock, proposed: proposed, head: head)
  }

  public func apply(message: String? = nil) throws {
    try CheckoutMutation.run(repos: [repo]) {
      guard try Self.validate(repo, branch, original) == head else {
        throw FleetError("The checkout changed. Refresh and review the update again.")
      }
      try Data(proposed.text.utf8).write(
        to: URL(fileURLWithPath: repo).appendingPathComponent("flake.lock"), options: .atomic)
      if let message {
        do {
          _ = try Commit.commitAndPushUnlocked(
            repo: repo, branch: branch, paths: ["flake.lock"], message: message,
            cancel: Cancellation())
        } catch { throw FleetError("Applied flake.lock locally. " + String(describing: error)) }
      }
    }
  }
}
