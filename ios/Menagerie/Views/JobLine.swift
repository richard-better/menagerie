import SwiftUI

/// A job under a machine's name: its last log line while it runs, then how it
/// ended.
struct JobLine: View {
  var job: SyncJob
  var body: some View {
    Group {
      if job.running {
        HStack(spacing: 6) {
          ProgressView().controlSize(.mini)
          Text(job.lines.last ?? "Starting…").lineLimit(1).foregroundStyle(Palette.muted)
        }
      } else if let result = job.result {
        Text(result).foregroundStyle(job.state == .succeeded ? Palette.green : Palette.amber)
      }
    }
    .font(.footnote)
  }
}
