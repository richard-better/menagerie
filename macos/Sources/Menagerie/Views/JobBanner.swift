import SwiftUI

/// The selected machine's latest sync or rollback, above its details, for one
/// that runs or finished while its log was not in focus.
struct JobBanner: View {
  var job: Job
  var showLog: () -> Void
  var dismiss: () -> Void
  var body: some View {
    HStack(spacing: 10) {
      JobState(job: job)
      Spacer()
      Button("Show Log", action: showLog).buttonStyle(.glass)
      if !job.running {
        Button("Dismiss", systemImage: "xmark", action: dismiss)
          .labelStyle(.iconOnly).buttonStyle(.borderless).help("Dismiss")
      }
    }
    .padding(.horizontal, Metrics.rowPadding).padding(.vertical, 10)
    .background(Palette.raised.opacity(0.5), in: .rect(cornerRadius: Metrics.cornerRadius))
  }
}
