import Foundation

extension GitHistory {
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
