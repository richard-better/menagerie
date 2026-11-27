import SwiftUI

/// A sync or rollback's output, following the tail while it runs.
struct JobLogView: View {
  var job: Job?
  var body: some View {
    if let job {
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          if job.running {
            ProgressView().controlSize(.small)
            Text("Running…")
          } else {
            Text(job.result ?? "Finished").lineLimit(2)
          }
          Spacer()
          if job.running { Button("Cancel", action: job.cancel.cancel) }
        }
        ScrollView {
          Text(job.text).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .defaultScrollAnchor(.bottom)
      }
    } else {
      ContentUnavailableView(
        "No Sync Yet", systemImage: "text.alignleft",
        description: Text("Sync output for this machine appears here."))
    }
  }
}
