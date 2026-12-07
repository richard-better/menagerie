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
  public static let format = "%H%x1f%P%x1f%ct%x1f%s%x1e"
  public static func parse(_ text: String) -> [Commit] {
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
}
