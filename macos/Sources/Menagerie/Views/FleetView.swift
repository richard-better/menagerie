import MenagerieCore
import SwiftUI

/// The fleet window: the machines in a strip across the top, the selected
/// machine in the panel below, pointed at by its notch.
struct FleetView: View {
  @Bindable var model: Model
  var body: some View {
    VStack(spacing: 0) {
      MachineStrip(model: model).padding(.bottom, 4)
      ScrollView {
        MachineDetails(model: model)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(Metrics.panelPadding).padding(.top, 10)
      }
      .defaultScrollAnchor(.top).id(model.selected)
      .transition(.opacity)
      .animation(.easeOut(duration: 0.15), value: model.selected)
      // Scrolled content stays inside the panel instead of drawing under the strip.
      .clipShape(NotchedPanel(fraction: selectedFraction))
      .background(
        NotchedPanel(fraction: selectedFraction).fill(Palette.panel)
          .animation(.snappy, value: selectedFraction))
    }
    .foregroundStyle(Palette.ink)
    .background(Palette.background)
    .inspector(isPresented: $model.isHistoryPresented) {
      HistoryPanel(model: model)
    }
    .navigationTitle(model.selected.isEmpty ? "Menagerie" : model.selected)
    .navigationSubtitle(subtitle)
    // One surface from the traffic lights down to the panel.
    .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
    .toolbar {
      // The fleet's actions sit by the traffic lights, apart from the machine's.
      ToolbarItemGroup(placement: .navigation) {
        Button("Refresh", systemImage: "arrow.clockwise", action: model.refresh)
          .help(
            model.updated.map {
              "Checked \($0.formatted(.relative(presentation: .named))). Check again now."
            } ?? "Check every machine now")
        Button("Edit Fleet File", systemImage: "list.bullet.rectangle", action: model.editFleet)
          .help("Edit the fleet file")
      }
      ToolbarItem(placement: .primaryAction) {
        Toggle(isOn: $model.isHistoryPresented) {
          Label("History", systemImage: "clock.arrow.trianglehead.counterclockwise.rotate.90")
        }
        .help("Show the checkout's history and where each machine is")
      }
    }
    .frame(minWidth: 680, minHeight: 520)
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
  private var selectedFraction: CGFloat {
    let order = model.fleet?.order ?? []
    return (CGFloat(order.firstIndex(of: model.selected) ?? 0) + 0.5) / CGFloat(max(1, order.count))
  }
}
