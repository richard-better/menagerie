import SwiftUI

/// A sync or rollback's state in a few words: running, done, or failed.
struct JobState: View {
  var job: Job
  var body: some View {
    HStack(spacing: 8) {
      if job.running {
        ProgressView().controlSize(.small)
        Text(job.action == .rollback ? "Rolling back…" : "Syncing…")
      } else {
        Image(systemName: failed ? "xmark.octagon.fill" : "checkmark.circle.fill")
          .foregroundStyle(failed ? Palette.amber : Palette.green).accessibilityHidden(true)
        Text(
          job.action == .rollback
            ? (failed ? "Rollback failed" : "Rolled back") : (failed ? "Sync failed" : "Synced"))
      }
    }
  }
  private var failed: Bool { !job.running && job.result != "Succeeded" }
}
