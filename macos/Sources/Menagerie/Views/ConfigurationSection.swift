import MenagerieCore
import SwiftUI

struct ConfigurationSection: View {
  let model: Model
  var body: some View {
    if let fleet = model.fleet, let repo = fleet.repoPath {
      Divider()
      VStack(alignment: .leading, spacing: 12) {
        Text("Configuration").font(Metrics.heading)
        HStack(spacing: 10) {
          Image(systemName: "folder").font(.title2)
          VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
              Text(URL(fileURLWithPath: repo).lastPathComponent).fontWeight(.semibold)
              Text("· \(fleet.branch)").foregroundStyle(Palette.muted)
            }.help("\(repo) · \(fleet.branch)")
            if let hash = model.revision(model.selected) {
              let generation = model.detailsReport(model.selected)?.probes.revision.value?
                .generation
              Text((generation.map { "Generation \($0) · " } ?? "") + hash.prefix(7))
                .font(.callout).foregroundStyle(Palette.muted).help(hash)
            }
          }.lineLimit(1).truncationMode(.middle)
          Spacer()
          nixButton
          Button {
            model.focus = .inputs
          } label: {
            HStack {
              Text("Flake Updates")
              Image(systemName: "chevron.right").font(.caption)
            }
          }.buttonStyle(.glass).controlSize(.large).fixedSize()
        }
      }
    } else if model.nixProfile != nil {
      Divider()
      HStack {
        Text("Configuration").font(Metrics.heading)
        Spacer()
        nixButton
      }
    }
  }

  @ViewBuilder private var nixButton: some View {
    if model.nixProfile != nil {
      Button {
        model.focus = .nix
      } label: {
        Label("Nix", systemImage: "shippingbox")
      }.buttonStyle(.glass).controlSize(.large).fixedSize()
        .help("Inspect generations, storage, configuration and builds")
    }
  }
}
