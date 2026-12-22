import SwiftUI

/// The selected machine's sync or rollback when it needs a person: it failed,
/// or waits for a sign-in. In amber, as the checkout's notice is.
struct JobBanner: View {
  var job: Job
  var showLog: () -> Void
  var dismiss: () -> Void
  var body: some View {
    HStack(spacing: 10) {
      Image(systemName: job.signIn == nil ? "xmark.octagon.fill" : "person.badge.key")
        .foregroundStyle(Palette.amber).accessibilityHidden(true)
      Text(job.signIn == nil ? JobState.words(job) : "Tailscale asks you to sign in")
      Spacer()
      if let signIn = job.signIn {
        Link("Sign In", destination: signIn).buttonStyle(.glass)
      } else {
        Button("Show Log", action: showLog).buttonStyle(.glass)
        Button("Dismiss", systemImage: "xmark", action: dismiss)
          .labelStyle(.iconOnly).buttonStyle(.borderless).help("Dismiss")
      }
    }
    .font(.callout)
    .padding(Metrics.rowPadding)
    .attention()
  }
}
