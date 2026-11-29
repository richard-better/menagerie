import Foundation

/// Recent history of the configuration checkout: the commits reachable from the
/// upstream branch, the local checkout and the machines' revisions, newest first
/// in topological order, with the tips that mark where each of those sits.
public struct GitHistory: Sendable, Equatable {
  public struct Commit: Sendable, Equatable, Identifiable {
    public var hash: String
    public var parents: [String]
    public var subject: String
    public var date: Date
    public var id: String { hash }
    public init(hash: String, parents: [String], subject: String, date: Date) {
      self.hash = hash
      self.parents = parents
      self.subject = subject
      self.date = date
    }
  }
  public var commits: [Commit]
  /// The branch the fleet follows, such as "main".
  public var branch: String
  /// Where origin's branch points, if it resolves.
  public var upstream: String?
  /// Where the local checkout's HEAD points, if it resolves.
  public var head: String?
  public init(commits: [Commit], branch: String, upstream: String?, head: String?) {
    self.commits = commits
    self.branch = branch
    self.upstream = upstream
    self.head = head
  }
  /// The most commits loaded; enough to place every machine without walking
  /// the whole repository.
  public static let limit = 80
  /// The `git log` format `parse` reads: hash, parents, commit time, subject.
  static let format = "%H%x1f%P%x1f%ct%x1f%s%x1e"
  static func parse(_ text: String) -> [Commit] {
    text.split(separator: "\u{1e}").compactMap { record in
      let fields = record.trimmingCharacters(in: .newlines).split(
        separator: "\u{1f}", maxSplits: 3, omittingEmptySubsequences: false)
      guard fields.count == 4, Revision.isValid(String(fields[0])),
        let seconds = TimeInterval(fields[2])
      else { return nil }
      return Commit(
        hash: String(fields[0]), parents: fields[1].split(separator: " ").map(String.init),
        subject: String(fields[3]), date: Date(timeIntervalSince1970: seconds))
    }
  }
  /// Loads the history around `upstream`, HEAD and `revisions`, which must
  /// already be known commits.
  static func load(
    repo: String, branch: String, upstream: String, revisions: [String],
    cancel: Cancellation = Cancellation()
  ) throws -> GitHistory {
    let resolve = { (rev: String) in
      (try? Runner.git(
        repo, ["rev-parse", "--verify", "--quiet", "--end-of-options", rev + "^{commit}"],
        cancel: cancel))?
        .trimmingCharacters(in: .whitespacesAndNewlines)
    }
    let upstreamHash = resolve(upstream)
    let head = resolve("HEAD")
    let tips = [upstreamHash, head].compactMap { $0 } + revisions
    guard !tips.isEmpty else {
      // Nothing resolves in an empty repository, or in no repository at all.
      _ = try Runner.git(repo, ["rev-parse", "--git-dir"], cancel: cancel)
      return GitHistory(commits: [], branch: branch, upstream: nil, head: nil)
    }
    let output = try Runner.git(
      repo,
      ["log", "--topo-order", "-n", String(limit), "--format=" + format, "--end-of-options"]
        + Array(Set(tips)).sorted(), cancel: cancel)
    return GitHistory(commits: parse(output), branch: branch, upstream: upstreamHash, head: head)
  }
}
