import MenagerieCore
import SwiftUI

struct NixPanel: View {
  let model: Model
  let fleet: Fleet
  let profile: NixProfile
  enum Page: String, CaseIterable {
    case generations = "Generations"
    case store = "Store"
    case inputs = "Inputs"
    case options = "Options"
    case plan = "Build Plan"
    case history = "Builds"
  }
  @State private var page = Page.generations
  var body: some View {
    let name = model.selected
    VStack(spacing: 12) {
      Picker("Nix", selection: $page) {
        ForEach(Page.allCases, id: \.self) { Text($0.rawValue).tag($0) }
      }.labelsHidden().pickerStyle(.segmented)
      Group {
        switch page {
        case .generations: GenerationPanel(profile: profile)
        case .store:
          NixRead(
            title: "Reading the store and checking roots", read: { try profile.store(cancel: $0) }
          ) {
            StorePanel(store: $0)
          }
        case .inputs:
          NixRead(
            title: "Reading flake.lock",
            read: { _ in
              guard let repo = fleet.repoPath else {
                throw FleetError("Add a checkout to the fleet file.")
              }
              return try FlakeGraph(FlakeLock.read(repo))
            }
          ) { InputGraph(graph: $0) }
        case .options:
          NixRead(
            title: "Evaluating options",
            read: { cancel in
              let eval = try NixEvaluation(fleet: fleet, name: name, cancel: cancel)
              return (eval.commit, try eval.options(cancel: cancel))
            }
          ) { OptionsPanel(commit: $0.0, options: $0.1) }
        case .plan:
          NixRead(
            title: "Checking builds and binary caches",
            read: { cancel in
              try NixEvaluation(fleet: fleet, name: name, cancel: cancel).plan(cancel: cancel)
            }
          ) { BuildPlanPanel(plan: $0) }
        case .history: BuildHistory(model: model)
        }
      }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }.padding(.vertical, 10)
  }
}
