import Foundation

/// Comparing machines with the checkout runs git, which only the Mac has.
extension Poller {
  public static func compare(
    _ fleet: Fleet, _ observations: [String: LiveReport], _ known: [String: LiveReport]
  ) async -> PollResult {
    if let repo = fleet.repoPath {
      return await Task.detached {
        var result = PollResult()
        let upstream = "origin/" + fleet.branch
        let revisions = Set(
          (Array(observations.values) + Array(known.values)).compactMap {
            $0.report?.probes.revision.value?.rev
          })
        for rev in revisions where Revision.isValid(rev) {
          do {
            let output = try Runner.git(
              repo,
              ["rev-list", "--left-right", "--count", "--end-of-options", upstream + "..." + rev])
            result.drift[rev] = try Counts.parse(output)
            result.changes[rev] = try? Runner.git(
              repo, ["log", "--format=%h %s", "--end-of-options", rev + ".." + upstream])
          } catch {
            result.driftErrors[rev] = String(describing: error).trimmingCharacters(
              in: .whitespacesAndNewlines)
          }
        }
        if let output = try? Runner.git(
          repo, ["rev-list", "--left-right", "--count", "--end-of-options", upstream + "...HEAD"]),
          let counts = try? Counts.parse(output),
          let dirty = try? Runner.git(
            repo, ["status", "--porcelain", "--untracked-files=normal", "--ignore-submodules=none"])
        {
          result.checkout = Checkout(counts: counts, dirty: !dirty.isEmpty)
        }
        // Only revisions that compared cleanly are known commits git log can start from.
        do {
          result.history = try GitHistory.load(
            repo: repo, branch: fleet.branch, upstream: upstream,
            revisions: Array(result.drift.keys))
        } catch {
          result.historyError = String(describing: error).trimmingCharacters(
            in: .whitespacesAndNewlines)
        }
        return result
      }.value
    }
    return PollResult()
  }
  public static func fetch(_ fleet: Fleet) async {
    guard let repo = fleet.repoPath else { return }
    await Task.detached {
      _ = try? Runner.run(
        Command(
          "/usr/bin/git",
          [
            "-C", repo, "fetch", "--quiet", "--no-write-fetch-head", "origin", "--end-of-options",
            "refs/heads/" + fleet.branch + ":refs/remotes/origin/" + fleet.branch,
          ], timeout: 30)
      )
    }.value
  }
}
