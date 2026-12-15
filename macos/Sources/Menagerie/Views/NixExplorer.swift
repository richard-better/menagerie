import MenagerieCore
import SwiftUI

struct NixExplorer: View {
  let model: Model
  @State private var compact = false

  var body: some View {
    let selected = model.explorerTab
    VStack(spacing: 0) {
      if compact { tabs.glassEffect().padding(.vertical, 6) }
      panel(selected).id(selected)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    .onGeometryChange(for: Bool.self) {
      $0.size.width < 880
    } action: {
      compact = $0
    }
    .toolbar {
      if !compact {
        ToolbarItem(placement: .principal) { tabs }
      }
    }
  }

  private var tabs: some View {
    let selected = model.explorerTab
    return HStack(spacing: 0) {
      ForEach(model.explorerTabs, id: \.self) { tab in
        let current = tab == selected
        Button {
          model.explorerTab = tab
        } label: {
          Text(tab.title).font(.callout.weight(.medium)).padding(.horizontal, 12).frame(height: 28)
            .contentShape(.capsule)
            .background(current ? Palette.selection : Color.clear, in: .capsule)
            .hoverHighlight(cornerRadius: 14)
        }.buttonStyle(.plain)
          .accessibilityAddTraits(current ? .isSelected : [])
      }
    }.fixedSize().padding(4)
  }

  @ViewBuilder private func panel(_ tab: ExplorerTab) -> some View {
    switch tab {
    case .builds:
      BuildHistory(model: model).padding(.horizontal, FleetView.titleInset).padding(.vertical, 12)
    case .inputs:
      if let repo = model.fleet?.repoPath {
        NixRead(
          title: "Reading flake.lock", failureTitle: "Couldn’t read flake.lock",
          read: { _ in try FlakeGraph(FlakeLock.read(repo)) }
        ) {
          InputGraph(graph: $0)
        }.id(repo).padding(.horizontal, FleetView.titleInset).padding(.vertical, 12)
      } else {
        Text("Add a repo to your fleet file.").padding()
      }
    case .generations, .store, .preview, .options:
      if let profile = model.nixProfile, let fleet = model.fleet {
        inspection(tab, fleet: fleet, profile: profile).id(profile)
          .padding(.horizontal, FleetView.titleInset).padding(.vertical, 10)
      } else {
        ContentUnavailableView("Nix Profile Unavailable", systemImage: "shippingbox")
      }
    }
  }

  @ViewBuilder private func inspection(_ tab: ExplorerTab, fleet: Fleet, profile: NixProfile)
    -> some View
  {
    let name = model.selected
    switch tab {
    case .generations: GenerationPanel(profile: profile)
    case .store:
      NixRead(
        title: "Reading the store and checking roots", failureTitle: "Couldn’t read the Nix store",
        read: { try profile.store(cancel: $0) },
        content: { StorePanel(store: $0) })
    case .options:
      NixRead(
        title: "Evaluating options", failureTitle: "Couldn’t evaluate options",
        read: { cancel in
          let eval = try NixEvaluation(fleet: fleet, name: name, cancel: cancel)
          return (eval.commit, try eval.options(cancel: cancel))
        }, content: { OptionsPanel(commit: $0.0, options: $0.1) })
    case .preview:
      NixRead(
        title: "Checking builds and binary caches", failureTitle: "Couldn’t preview sync",
        read: { cancel in
          try NixEvaluation(fleet: fleet, name: name, cancel: cancel).plan(cancel: cancel)
        },
        content: { plan in
          BuildPlanPanel(plan: plan).toolbar {
            ToolbarItem(placement: .primaryAction) {
              Button("Sync", action: model.syncSelected).buttonStyle(.glassProminent).tint(
                Palette.tint
              )
              .disabled(!model.canDeploySelected || model.history?.head != plan.commit)
              .help("Sync the current checkout. Refresh the preview if the commit has changed.")
            }
          }
        })
    default: EmptyView()
    }
  }
}
