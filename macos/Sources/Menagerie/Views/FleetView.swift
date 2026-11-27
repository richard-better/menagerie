import MenagerieCore
import SwiftUI

/// The fleet window: machines in a sidebar, the selected machine in the detail.
struct FleetView: View {
  @Bindable var model: Model
  var body: some View {
    NavigationSplitView {
      MachineSidebar(model: model)
        .navigationSplitViewColumnWidth(min: 200, ideal: 240, max: 320)
    } detail: {
      ScrollView {
        MachineDetails(model: model)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(Metrics.panelPadding)
      }
      .defaultScrollAnchor(.top).id(model.selected)
      .background(Palette.panel)
      .inspector(isPresented: $model.isHistoryPresented) {
        HistoryPanel(model: model).tint(Palette.tint)
      }
      // The window keeps the machine's name for the Window menu and Mission
      // Control; the detail shows it large, so the toolbar does not repeat it.
      .navigationTitle(model.selected.isEmpty ? "Menagerie" : model.selected)
      .toolbar(removing: .title)
      .toolbar {
        ToolbarSpacer(.flexible)
        ToolbarItemGroup {
          Button("Refresh", systemImage: "arrow.clockwise", action: model.refresh)
            .help(
              model.updated.map {
                "Checked \($0.formatted(.relative(presentation: .named))). Check again now."
              } ?? "Check every machine now")
          Button("Edit Fleet File", systemImage: "doc.text", action: model.editFleet)
            .help("Edit the fleet file")
        }
        ToolbarItem {
          Button("History", systemImage: "clock.arrow.trianglehead.counterclockwise.rotate.90") {
            model.isHistoryPresented.toggle()
          }
          .help("Show the checkout's history and where each machine is")
        }
      }
    }
    .foregroundStyle(Palette.ink)
    .tint(Palette.tint)
    .frame(minWidth: 760, minHeight: 520)
    .sheet(isPresented: $model.isCommitSheetPresented) { CommitSheet(model: model) }
    .confirmationDialog(
      "Roll back \(model.rollbackRequest ?? "")?", isPresented: $model.isConfirmingRollback,
      titleVisibility: .visible
    ) {
      Button("Roll Back", role: .destructive, action: model.confirmRollback)
    } message: {
      Text(
        "This switches the machine to its previous generation. Sync again to return to your checkout."
      )
    }
  }
}
