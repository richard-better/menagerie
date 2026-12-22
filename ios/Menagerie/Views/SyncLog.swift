import SwiftUI

/// A job's log as it arrives, following the end. The rebuild runs on the
/// machine on its own, so closing this or the app leaves it running.
struct SyncLog: View {
  @Environment(FleetStore.self) private var store
  @Environment(\.dismiss) private var dismiss
  var job: SyncJob
  /// Where the time went, instead of what was printed.
  @State private var showsTrace = false
  var body: some View {
    NavigationStack {
      Group {
        if showsTrace { JobTrace(trace: job.trace) } else { log }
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
            Button(job.stopping ? "Stopping…" : "Cancel", role: .destructive) {
              store.cancel(job.machine)
            }
            .disabled(job.stopping || job.remote == nil && store.source != .demo)
          }
        }
        ToolbarSpacer(.flexible, placement: .bottomBar)
        ToolbarItemGroup(placement: .bottomBar) {
          choice("Log", icon: "text.alignleft", trace: false)
          choice("Trace", icon: "chart.bar.xaxis", trace: true)
        }
      }
    }
    .presentationDetents([.medium, .large])
    .presentationBackground(Palette.background)
  }
  /// One of two buttons sharing the toolbar's glass, as the disk's styles do.
  private func choice(_ title: String, icon: String, trace: Bool) -> some View {
    Button(title, systemImage: icon) { showsTrace = trace }
      .tint(showsTrace == trace ? Palette.accent : Palette.muted)
      .accessibilityAddTraits(showsTrace == trace ? .isSelected : [])
  }
  private var log: some View {
    ScrollViewReader { proxy in
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 3) {
          if job.signIn != nil {
            SignInRow().padding(.bottom, 8)
          }
          if job.running {
            Text("Keeps running on \(job.machine) if you close the app.")
              .font(.footnote).foregroundStyle(Palette.muted).padding(.bottom, 8)
          }
          ForEach(job.shown.enumerated(), id: \.offset) { index, line in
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
      .onChange(of: job.shown.count) {
        withAnimation { proxy.scrollTo(job.shown.count - 1, anchor: .bottom) }
      }
      .onChange(of: job.state) {
        withAnimation { proxy.scrollTo("result", anchor: .bottom) }
      }
    }
  }
}
