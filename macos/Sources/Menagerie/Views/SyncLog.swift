import SwiftUI

/// A sync or rollback in focus: its state and actions on top, its output
/// filling the rest and following new lines as they arrive.
struct SyncLog: View {
  var job: Job?
  var body: some View {
    if let job {
      VStack(alignment: .leading, spacing: 14) {
        HStack(spacing: 8) {
          JobState(job: job).font(.headline)
          Spacer()
          if job.running {
            Button("Cancel", action: job.cancel.cancel).buttonStyle(.glass)
          }
        }
        if !job.running && job.result != "Succeeded", let result = job.result {
          Text(result).font(.callout).foregroundStyle(Palette.amber).textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
        }
        if let signIn = job.signIn {
          HStack(spacing: 8) {
            Link(destination: signIn) { Text("Sign In to Tailscale…") }
              .buttonStyle(.glassProminent).tint(Palette.tint)
            Text("Then sync again.").font(.callout).foregroundStyle(Palette.muted)
          }
        }
        ScrollView {
          Text(job.text.isEmpty ? "No output yet." : job.text)
            .font(.system(.callout, design: .monospaced)).foregroundStyle(Palette.ink)
            .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            .padding(Metrics.rowPadding)
        }
        .defaultScrollAnchor(.bottom)
        .background(Palette.raised.opacity(0.5), in: .rect(cornerRadius: Metrics.cornerRadius))
      }
    } else {
      ContentUnavailableView(
        "No Sync", systemImage: "arrow.trianglehead.2.clockwise",
        description: Text("Sync this machine to see its log here."))
    }
  }
}
