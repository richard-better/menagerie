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
      .transition(.opacity)
      .animation(.easeOut(duration: 0.15), value: model.selected)
      .background(Palette.panel)
      .inspector(isPresented: $model.isHistoryPresented) {
        HistoryPanel(model: model)
      }
      .navigationTitle(model.selected.isEmpty ? "Menagerie" : model.selected)
      .navigationSubtitle(subtitle)
      .toolbar {
        Toggle(isOn: $model.isHistoryPresented) {
          Label("History", systemImage: "clock.arrow.trianglehead.counterclockwise.rotate.90")
        }
        .help("Show the checkout's history and where each machine is")
      }
      // Ink on the detail only: on the sidebar it would override the selected
      // row's white.
      .foregroundStyle(Palette.ink)
    }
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
  private var subtitle: String {
    guard let machine = model.fleet?.machines[model.selected] else { return "" }
    return machineToolbarSubtitle(machine, report: model.detailsReport(model.selected))
  }
}
