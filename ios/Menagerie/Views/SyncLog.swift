import SwiftUI

/// A job's log as it arrives, following the end. The rebuild runs on the
/// machine on its own, so closing this or the app leaves it running.
struct SyncLog: View {
  @Environment(FleetStore.self) private var store
  @Environment(\.dismiss) private var dismiss
  var job: SyncJob
  var body: some View {
    NavigationStack {
      ScrollViewReader { proxy in
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 3) {
            if job.running {
              Text("Keeps running on \(job.machine) if you close the app.")
                .font(.footnote).foregroundStyle(Palette.muted).padding(.bottom, 8)
            }
            ForEach(job.lines.enumerated(), id: \.offset) { index, line in
              Text(line)
                .font(.system(.caption2, design: .monospaced))
                .fontWeight(line.hasPrefix("▸") ? .semibold : .regular)
                .foregroundStyle(line.hasPrefix("▸") ? Palette.accent : Palette.ink)
                .id(index)
            }
            if let result = job.result {
              Text(result).font(.callout.weight(.semibold))
                .foregroundStyle(job.state == .succeeded ? Palette.green : Palette.amber)
                .padding(.top, 8).id("result")
            }
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(16)
          .textSelection(.enabled)
        }
        .onChange(of: job.lines.count) {
          withAnimation { proxy.scrollTo(job.lines.count - 1, anchor: .bottom) }
        }
        .onChange(of: job.state) {
          withAnimation { proxy.scrollTo("result", anchor: .bottom) }
        }
      }
      .background(Palette.background)
      .navigationTitle(job.title)
      .navigationBarTitleDisplayMode(.inline)
      .navigationSubtitle(job.running ? "Running on \(job.machine)" : job.result ?? "")
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(role: .close) { dismiss() }
        }
        if job.running {
          ToolbarItem(placement: .bottomBar) {
            Button("Cancel", role: .destructive) {
              store.cancel(job.machine)
            }
          }
        }
      }
    }
    .presentationDetents([.medium, .large])
    .presentationBackground(Palette.background)
  }
}
