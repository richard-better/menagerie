import MenagerieCore
import SwiftUI

struct GenerationPanel: View {
  let profile: NixProfile
  @State private var mode = ClosureList.Mode.packages
  @State private var generations: NixProfile.Generations?
  @State private var from: UInt64 = 0
  @State private var to: UInt64 = 0
  @State private var comparison: NixComparison?
  @State private var failure: String?
  @State private var refresh = UUID()

  var body: some View {
    VStack(spacing: 12) {
      if let generations {
        HStack {
          picker("From", $from, generations)
          Image(systemName: "arrow.right").foregroundStyle(Palette.muted)
          picker("To", $to, generations)
          Spacer()
          if from != to {
            Picker("Show", selection: $mode) {
              Text("Packages").tag(ClosureList.Mode.packages)
              Text("Paths").tag(ClosureList.Mode.paths)
              Text("All in #\(to)").tag(ClosureList.Mode.inventory)
            }.pickerStyle(.segmented).labelsHidden().controlSize(.large).fixedSize().tint(
              Palette.segmentTint)
          }

        }
      }
      if let failure {
        ContentUnavailableView {
          Label("Can’t Read Nix Generations", systemImage: "exclamationmark.triangle")
        } description: {
          Text(failure).textSelection(.enabled)
        } actions: {
          Button("Try Again") { refresh = UUID() }
        }
      } else if let comparison {
        ClosureList(comparison: comparison, from: from, to: to, mode: $mode)
          .id([from, to])
      } else {
        ProgressView("Reading Nix Generations…").frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }
    .padding(.vertical, 12)
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        Button("Refresh", systemImage: "arrow.clockwise") { refresh = UUID() }
      }
    }
    .task(id: refresh) {
      generations = nil
      comparison = nil
      failure = nil
      await load({ [profile] in try profile.generations(cancel: $0) }) { list in
        if !list.numbers.contains(from) || !list.numbers.contains(to) {
          from = list.base
          to = list.target
        }
        generations = list
      }
    }
    .task(id: generations == nil ? [] : [from, to]) {
      guard generations != nil else { return }
      comparison = nil
      failure = nil
      await load({ [profile, from, to] in
        try profile.compare(from: from, to: to, cancel: $0)
      }) { comparison = $0 }
    }
  }

  private func picker(_ title: String, _ selection: Binding<UInt64>, _ list: NixProfile.Generations)
    -> some View
  {
    Picker(title, selection: selection) {
      ForEach(list.numbers, id: \.self) { number in
        Text("#\(number)" + (number == list.current ? " · Current" : "")).tag(number)
      }
    }.labelsHidden().controlSize(.large).buttonStyle(.glass).fixedSize()
  }

  private func load<T: Sendable>(
    _ work: @escaping @Sendable (Cancellation) throws -> T, apply: (T) -> Void
  ) async {
    let cancel = Cancellation()
    await withTaskCancellationHandler {
      do {
        let value = try await Task.detached(priority: .userInitiated) { try work(cancel) }.value
        if !Task.isCancelled { apply(value) }
      } catch {
        if !Task.isCancelled { failure = String(describing: error) }
      }
    } onCancel: {
      cancel.cancel()
    }
  }
}
