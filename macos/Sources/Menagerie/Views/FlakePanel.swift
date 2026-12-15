import MenagerieCore
import SwiftUI

struct FlakePanel: View {
  let model: Model
  @Bindable var state: FlakeState
  let repo: String
  let branch: String
  @State private var inspected: String?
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
  var body: some View {
    let inputs = state.orderedInputs
    let current = inputs.first { $0.id == inspected } ?? inputs.first
    let targets = state.targets
    VStack(spacing: 0) {
      if let error = state.error {
        HStack {
          Text(error).lineLimit(4).textSelection(.enabled).help(error)
          Spacer()
          Button("Dismiss", systemImage: "xmark.circle.fill") { state.error = nil }.labelStyle(
            .iconOnly
          ).buttonStyle(.plain)
        }.foregroundStyle(Palette.amber).padding(10)
      }
      if inputs.isEmpty {
        if state.checking {
          ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
          ContentUnavailableView(
            "No Flake Inputs", systemImage: "shippingbox", description: Text(repo))
        }
      } else {
        GeometryReader { proxy in
          HStack(spacing: 0) {
            ScrollView {
              LazyVStack(spacing: 2) {
                ForEach(inputs) { input in
                  FlakeRow(input: input, state: state, selected: current?.id == input.id) {
                    inspected = input.id
                  }
                }
              }.padding(.vertical, 8)
            }.frame(width: min(320, proxy.size.width * 0.38))
              .background(Palette.background)
              .contextMenu {
                ForEach(Filter.allCases, id: \.self) { item in
                  Button("Select \(item.rawValue) Updates") {
                    state.selection = Set(
                      inputs.filter {
                        state.selectable($0) && item.includes($0.id)
                      }.map(\.id))
                  }
                }
                Button("Deselect All") { state.selection.removeAll() }
              }
              .disabled(preparing != nil)
            if let current { FlakeInspector(input: current, state: state).id(current.id) }
          }
        }
      }
    }
    .toolbar {
      ToolbarItemGroup(placement: .primaryAction) {
        if preparing != nil {
          ProgressView().controlSize(.small)
          Button("Cancel") { preparing?.cancel() }
        } else {
          Button("Inspect Inputs", systemImage: "point.3.connected.trianglepath.dotted") {
            model.focus = .inputGraph
          }.labelStyle(.titleAndIcon).help("Inspect the lock graph and nixpkgs pins")
          if state.checking { ProgressView().controlSize(.small).help("Checking GitHub") }
          Button("Check Again", systemImage: "arrow.clockwise") {
            force = true
            state.refresh = UUID()
          }
          .labelStyle(.titleAndIcon).disabled(state.checking).help("Check for updates")
          Button(targets.count == 1 ? "Review 1 Update…" : "Review \(targets.count) Updates…") {
            prepare(targets)
          }
          .buttonStyle(.glassProminent).tint(Palette.tint).disabled(
            targets.isEmpty || state.checking
          )
          .help("Review changes to the checked inputs")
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
    }
    .sheet(item: $proposal) { update in
      FlakeReview(update: update) {
        state.selection.removeAll()
        state.refresh = UUID()
        model.refresh()
      }
    }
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
