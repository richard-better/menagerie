import SwiftUI
import UIKit

/// Where a machine's history opens in the navigation stack.
struct HistoryRoute: Hashable {
  var machine: String
}

/// A machine's configuration history as a commit graph, on its own screen as
/// on the Mac. The generations it built are marked on their commits; tapping
/// one rolls back to it, and tapping a commit it never built builds it.
struct HistoryScreen: View {
  @Environment(FleetStore.self) private var store
  var name: String
  @State private var pending: SyncJob.Action?
  @State private var log: SyncJob?
  var body: some View {
    let busy = store.jobs[name]?.running == true
    ScrollView {
      LazyVStack(spacing: 0) {
        ForEach(store.history(name)) { item in
          Button {
            if let action = action(for: item) { pending = action }
          } label: {
            HistoryRow(item: item, lanes: store.lanes)
          }
          .buttonStyle(.plain)
          .disabled(busy)
          .contextMenu {
            if let action = action(for: item) {
              Button(menuTitle(action), systemImage: icon(action)) { pending = action }
                .disabled(busy)
            }
            Button("Copy Commit Hash", systemImage: "doc.on.doc") {
              UIPasteboard.general.string = item.commit.rev
            }
          } preview: {
            CommitPreview(item: item)
          }
        }
      }
      .padding(.horizontal, 16).padding(.vertical, 8)
    }
    .background(Palette.panel)
    .navigationTitle("History")
    .navigationSubtitle(name)
    .navigationBarTitleDisplayMode(.inline)
    .safeAreaInset(edge: .bottom) {
      if let job = store.jobs[name] {
        JobBanner(job: job) { log = job }.padding(.horizontal, 16)
      }
    }
    .animation(.default, value: store.jobs[name]?.state)
    .sheet(item: $log) { SyncLog(job: $0) }
    .confirmationDialog(
      pending.map(title) ?? "", isPresented: confirming, titleVisibility: .visible,
      presenting: pending
    ) { action in
      Button(buttonTitle(action)) { log = store.run(action, on: name) }
    } message: { action in
      Text(message(action))
    }
  }
  private func action(for item: HistoryItem) -> SyncJob.Action? {
    guard !item.running else { return nil }
    if let generation = item.generation { return .rollBack(generation: generation) }
    return .build(rev: item.commit.rev)
  }
  private var confirming: Binding<Bool> {
    Binding {
      pending != nil
    } set: {
      if !$0 { pending = nil }
    }
  }
  private func title(_ action: SyncJob.Action) -> String {
    switch action {
    case .sync: "Sync \(name)?"
    case .build(let rev): "Build \(rev.prefix(7)) on \(name)?"
    case .rollBack(let generation): "Roll back \(name) to generation \(generation)?"
    }
  }
  private func buttonTitle(_ action: SyncJob.Action) -> String {
    switch action {
    case .sync: "Sync"
    case .build: "Build"
    case .rollBack: "Roll Back"
    }
  }
  private func menuTitle(_ action: SyncJob.Action) -> String {
    switch action {
    case .sync: "Sync"
    case .build: "Build This Commit"
    case .rollBack(let generation): "Roll Back to Generation \(generation)"
    }
  }
  private func icon(_ action: SyncJob.Action) -> String {
    switch action {
    case .sync, .build: "hammer"
    case .rollBack: "arrow.uturn.backward"
    }
  }
  private func message(_ action: SyncJob.Action) -> String {
    switch action {
    case .sync: "Builds the newest commit on main and switches to it."
    case .build: "Builds this commit as a new generation and switches to it."
    case .rollBack: "Switches back to a generation already on the machine. Nothing is rebuilt."
    }
  }
}
