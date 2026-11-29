import SwiftUI

/// A sync or rollback's state in a few words: running, done, or failed.
struct JobState: View {
  var job: Job
  var body: some View {
    HStack(spacing: 8) {
      if job.running {
        ProgressView().controlSize(.small)
      } else {
        Image(systemName: Self.failed(job) ? "xmark.octagon.fill" : "checkmark.circle.fill")
          .foregroundStyle(Self.failed(job) ? Palette.amber : Palette.green)
          .accessibilityHidden(true)
      }
      Text(Self.words(job))
    }
  }
  /// The state in words, for the banner and the log's toolbar.
  static func words(_ job: Job) -> String {
    let running = job.action.running
    if job.running { return running.prefix(1) + running.dropFirst().lowercased() + "…" }
    if failed(job) { return job.action.noun.capitalized + " failed" }
    return job.action.done
  }
  static func failed(_ job: Job) -> Bool { !job.running && job.result != "Succeeded" }
}
