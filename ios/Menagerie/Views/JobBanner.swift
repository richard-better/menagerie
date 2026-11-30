import SwiftUI

/// The machine's job at the top of its page; tapping it opens the log.
struct JobBanner: View {
  var job: SyncJob
  var open: () -> Void
  var body: some View {
    Button(action: open) {
      HStack(spacing: 12) {
        VStack(alignment: .leading, spacing: 4) {
          Text(job.title).font(.headline).foregroundStyle(Palette.ink)
          JobLine(job: job)
        }
        Spacer()
        Text("Log").foregroundStyle(Palette.accent)
        Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
          .foregroundStyle(Palette.muted)
      }
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .card()
    .transition(.move(edge: .top).combined(with: .opacity))
  }
}
