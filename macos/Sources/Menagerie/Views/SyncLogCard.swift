import SwiftUI

/// The selected machine's latest sync or rollback, inline under its actions: a
/// spinner and Cancel while it runs, then its result. The output is open while
/// running or after a failure, and folds away after a success.
struct SyncLogCard: View {
  var job: Job
  var dismiss: () -> Void
  @State private var expanded: Bool?
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 8) {
        if job.running {
          ProgressView().controlSize(.small)
          Text("Running…").font(.headline)
        } else {
          Image(systemName: failed ? "xmark.octagon.fill" : "checkmark.circle.fill")
            .foregroundStyle(failed ? Palette.amber : Palette.green).accessibilityHidden(true)
          Text(failed ? "Failed" : "Succeeded").font(.headline)
        }
        Spacer()
        Button(showsOutput ? "Hide Output" : "Show Output") { expanded = !showsOutput }
          .buttonStyle(.borderless)
        if job.running {
          Button("Cancel", action: job.cancel.cancel).buttonStyle(.glass)
        } else {
          Button("Dismiss", systemImage: "xmark", action: dismiss)
            .labelStyle(.iconOnly).buttonStyle(.borderless).help("Dismiss")
        }
      }
      if failed, let result = job.result {
        Text(result).font(.callout).foregroundStyle(Palette.amber).lineLimit(3)
          .textSelection(.enabled)
      }
      if let signIn = job.signIn {
        HStack(spacing: 8) {
          Link(destination: signIn) { Text("Sign In to Tailscale…") }
            .buttonStyle(.glassProminent).tint(Palette.tint)
          Text("Then sync again.").font(.callout).foregroundStyle(Palette.muted)
        }
      }
      if showsOutput {
        ScrollView {
          Text(job.text.isEmpty ? "No output yet." : job.text)
            .font(.system(.caption, design: .monospaced)).foregroundStyle(Palette.muted)
            .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxHeight: 220)
        .defaultScrollAnchor(.bottom)
      }
    }
    .padding(Metrics.rowPadding)
    .background(Palette.raised.opacity(0.5), in: .rect(cornerRadius: Metrics.cornerRadius))
  }
  private var failed: Bool { !job.running && job.result != "Succeeded" }
  private var showsOutput: Bool { expanded ?? (job.running || failed) }
}
