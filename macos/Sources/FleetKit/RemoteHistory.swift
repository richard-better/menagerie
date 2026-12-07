import Foundation

/// The configuration repo's history read from a machine's own checkout, for a
/// device with no checkout of its own: the iPhone. One script fetches the
/// branch there, counts how far each machine's commit is from it and prints
/// the log around them, as the Mac reads its own checkout.
public enum RemoteHistory {
  public struct Result: Sendable, Equatable {
    public var history: GitHistory
    /// How far each known machine commit is from origin's branch.
    public var drift: [String: Counts]
    public init(history: GitHistory, drift: [String: Counts]) {
      self.history = history
      self.drift = drift
    }
  }
  /// The script, run in the machine's login shell from its home directory. It
  /// holds no backslashes, as `RemoteScripts` explains. A fetch that fails
  /// leaves the checkout's last view of origin, which is still worth showing.
  public static func script(repo: String, branch: String, revisions: [String]) -> String {
    let remote = shellQuote("refs/remotes/origin/" + branch)
    let revisions = Set(revisions.filter(Revision.isValid)).sorted().joined(separator: " ")
    return """
      cd \(shellPath(repo)) || exit 1
      git fetch --quiet --no-write-fetch-head origin \(shellQuote("refs/heads/\(branch):refs/remotes/origin/\(branch)")) >&2
      up=$(git rev-parse --verify --quiet \(remote)) || { echo 'The checkout has no origin/\(branch)' >&2; exit 1; }
      echo "upstream $up"
      known=""
      for rev in \(revisions); do
        git rev-parse --verify --quiet "$rev^{commit}" >/dev/null || continue
        echo "drift $rev $(git rev-list --left-right --count "$up...$rev")"
        known="$known $rev"
      done
      echo log
      git log --topo-order -n \(GitHistory.limit) --format='\(GitHistory.format)' --end-of-options $up $known
      """
  }
  /// Reads what `script` printed.
  public static func parse(_ output: String, branch: String) throws -> Result {
    guard let split = output.range(of: "\nlog\n") else {
      throw FleetError("The machine's checkout printed no history")
    }
    var upstream: String?
    var drift: [String: Counts] = [:]
    for line in output[..<split.lowerBound].split(separator: "\n") {
      let words = line.split(separator: " ", maxSplits: 2)
      switch (words.first, words.count) {
      case ("upstream", 2) where Revision.isValid(String(words[1])):
        upstream = String(words[1])
      case ("drift", 3) where Revision.isValid(String(words[1])):
        drift[String(words[1])] = try? Counts.parse(String(words[2]))
      default: continue
      }
    }
    guard let upstream else { throw FleetError("The machine's checkout has no origin/\(branch)") }
    let commits = GitHistory.parse(String(output[split.upperBound...]))
    return Result(
      history: GitHistory(commits: commits, branch: branch, upstream: upstream, head: nil),
      drift: drift)
  }
}
