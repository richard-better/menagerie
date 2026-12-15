import MenagerieCore
import SwiftUI

struct FlakePanel: View {
  let model: Model
  @Bindable var state: FlakeState
  let repo: String
  let branch: String
  @State private var filter = Filter.all
  enum Filter: String, CaseIterable {
    case all = "All"
    case nix = "Nix"
    case brew = "Homebrew"

    func includes(_ name: String) -> Bool {
      let brew = name.hasPrefix("homebrew-") || name == "brew-src" || name == "nix-homebrew"
      return self == .all || (self == .brew) == brew
    }
  }
  @State private var preparing: Cancellation?
  @State private var proposal: FlakeUpdate?
  @State private var force = false
  private var inputs: [FlakeLock.Input] {
    state.lock?.inputs.filter { filter.includes($0.id) } ?? []
  }
  private var targets: [String] {
    inputs.filter { $0.canUpdate && (state.selection.isEmpty || state.selection.contains($0.id)) }
      .map(\.id)
  }
  var body: some View {
    VStack(spacing: 0) {
      if let error = state.error {
        HStack {
          Text(error).lineLimit(4).textSelection(.enabled).help(error)
          Spacer()
          Button("Dismiss", systemImage: "xmark.circle.fill") { state.error = nil }.labelStyle(
            .iconOnly
          ).buttonStyle(.plain)
        }.foregroundStyle(Palette.amber).padding(.vertical, 10)
      }
      if inputs.isEmpty && state.lock?.inputs.isEmpty == false {
        ContentUnavailableView("No \(filter.rawValue) Inputs", systemImage: "shippingbox")
      } else if inputs.isEmpty {
        if state.checking {
          ProgressView()
        } else {
          ContentUnavailableView(
            "No Flake Inputs", systemImage: "shippingbox", description: Text(repo))
        }
      } else {
        HStack(spacing: 12) {
          Text("Input").padding(.leading, 32).frame(maxWidth: .infinity, alignment: .leading)
          Text("Locked").frame(width: 106, alignment: .leading)
          Text("Changes").frame(width: 132, alignment: .trailing)
          Color.clear.frame(width: 86, height: 1)
        }.font(.callout.weight(.medium)).foregroundStyle(Palette.muted).padding(.vertical, 10)
        Divider()
        ScrollView {
          LazyVStack(spacing: 0) {
            ForEach(inputs) { input in row(input) }
          }.padding(.bottom, 16)
        }.id(filter).disabled(preparing != nil)
      }
    }
    .padding(.horizontal, FleetView.titleInset)
    .toolbar {
      ToolbarItem(placement: .principal) {
        Picker("Inputs", selection: $filter) {
          ForEach(Filter.allCases, id: \.self) { item in Text(item.rawValue).tag(item) }
        }.pickerStyle(.segmented).labelsHidden().disabled(preparing != nil)
          .onChange(of: filter) { state.selection.removeAll() }
      }
      ToolbarItemGroup(placement: .primaryAction) {
        if preparing != nil {
          ProgressView().controlSize(.small)
          Button("Cancel") { preparing?.cancel() }
        } else {
          if state.checking { ProgressView().controlSize(.small).help("Checking GitHub") }
          Button("Check Again", systemImage: "arrow.clockwise") {
            force = true
            state.refresh = UUID()
          }
          .disabled(state.checking).help("Check for updates")
          Button(state.selection.isEmpty ? "Update All…" : "Update \(state.selection.count)…") {
            prepare(targets)
          }
          .buttonStyle(.glassProminent).tint(Palette.tint).disabled(targets.isEmpty)
          .help("Review updates to the selected inputs or all unpinned inputs in this list")
        }
      }
    }
    .task(id: state.owners) { await state.loadAvatars() }
    .task(id: state.refresh) {
      repeat {
        await state.load(repo, branch: branch, force: force)
        force = false
        do { try await Task.sleep(for: .seconds(1800)) } catch { return }
      } while !Task.isCancelled
    }
    .onDisappear {
      preparing?.cancel()
      state.selection.removeAll()
    }
    .sheet(item: $proposal) { update in
      FlakeReview(update: update) {
        state.selection.removeAll()
        state.refresh = UUID()
        model.refresh()
      }
    }
  }
  private func row(_ input: FlakeLock.Input) -> some View {
    FlakeRow(
      input: input, image: input.owner.flatMap { state.avatars[$0] }, check: state.checks[input.id],
      failure: state.failures[input.id], selection: $state.selection
    ) { prepare([input.id]) }
  }
  private func prepare(_ names: [String]) {
    guard let lock = state.lock, preparing == nil else { return }
    let cancel = Cancellation()
    preparing = cancel
    state.error = nil
    Task {
      defer { preparing = nil }
      do {
        let update = try await Task.detached {
          try FlakeUpdate.prepare(
            repo: repo, branch: branch, lock: lock, names: names, cancel: cancel)
        }.value
        if !cancel.isCancelled { proposal = update }
      } catch {
        if !cancel.isCancelled { state.error = String(describing: error) }
      }
    }
  }
}
