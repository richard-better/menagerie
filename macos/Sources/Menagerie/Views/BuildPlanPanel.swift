import MenagerieCore
import SwiftUI

struct BuildPlanPanel: View {
  let plan: NixEvaluation.Plan
  @State private var notes = false
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("Dry run · \(plan.commit.prefix(8))").font(Metrics.heading)
        Spacer()
        if plan.downloads.isEmpty && !plan.builds.isEmpty {
          Label("No cache downloads reported", systemImage: "arrow.down.circle").foregroundStyle(
            Palette.muted)
        }
        if let transfer = plan.transfer { Text(transfer).foregroundStyle(Palette.muted) }
      }
      Divider()
      HStack(alignment: .top, spacing: 16) {
        if plan.hasUnclassifiedOutput {
          Label(
            "Couldn’t determine planned work. Inspect the Nix output below.",
            systemImage: "exclamationmark.triangle"
          ).foregroundStyle(Palette.amber)
        } else if plan.builds.isEmpty && plan.downloads.isEmpty {
          ContentUnavailableView("No builds or downloads planned", systemImage: "checkmark.circle")
        } else {
          if !plan.builds.isEmpty { paths("Build", icon: "hammer", items: plan.builds) }
          if !plan.downloads.isEmpty {
            if !plan.builds.isEmpty { Divider() }
            paths("From caches", icon: "arrow.down.circle", items: plan.downloads)
          }
        }
      }
      if !plan.notes.isEmpty {
        DisclosureGroup("Nix output", isExpanded: $notes) {
          ScrollView {
            Text(plan.notes.joined(separator: "\n")).font(.callout.monospaced()).textSelection(
              .enabled)
          }.frame(maxHeight: 110)
        }
      }
    }
  }

  private func paths(_ title: String, icon: String, items: [String]) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      Label("\(title) · \(items.count)", systemImage: icon).fontWeight(.semibold)
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 10) {
          ForEach(items.indices, id: \.self) { i in
            Text(NixComparison.Entry.name(of: items[i])).lineLimit(1).truncationMode(.middle)
              .help(items[i]).textSelection(.enabled)
          }

        }.frame(maxWidth: .infinity, alignment: .leading)
      }
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
}
