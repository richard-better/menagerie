import MenagerieCore
import SwiftUI

struct BuildPlanPanel: View {
  let plan: NixEvaluation.Plan
  @State private var notes = false
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Label(
          "Commit \(plan.commit.prefix(8))",
          systemImage: "point.topleft.down.to.point.bottomright.curvepath"
        ).foregroundStyle(Palette.muted)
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
          if !plan.builds.isEmpty {
            paths(plan.builds.count == 1 ? "build" : "builds", icon: "hammer", items: plan.builds)
          }
          if !plan.downloads.isEmpty {
            if !plan.builds.isEmpty { Divider() }
            paths(
              plan.downloads.count == 1 ? "cache download" : "cache downloads",
              icon: "arrow.down.circle", items: plan.downloads)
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
      Label("\(items.count) \(title)", systemImage: icon).font(.title2.weight(.semibold)).padding(
        .leading, 8)
      ScrollView {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 310), spacing: 16)], spacing: 0) {
          ForEach(items.indices, id: \.self) { i in
            HStack(spacing: 10) {
              Image(systemName: "shippingbox").foregroundStyle(Palette.accent)
              Text(NixComparison.Entry.name(of: items[i])).lineLimit(1).truncationMode(.middle)
                .help(items[i]).textSelection(.enabled)
              Spacer(minLength: 0)
            }.padding(.horizontal, 10).frame(height: 38).contentShape(.rect).hoverHighlight()
              .contextMenu {
                Button("Copy Store Path", systemImage: "doc.on.doc") {
                  NSPasteboard.general.clearContents()
                  NSPasteboard.general.setString(items[i], forType: .string)
                }
              }
          }

        }.frame(maxWidth: .infinity, alignment: .leading)
      }
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
}
