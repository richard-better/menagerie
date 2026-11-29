import MenagerieCore
import SwiftUI

/// The fleet window: the machines in a column down the left, the selected
/// machine in the panel beside it, pointed at by its notch.
struct FleetView: View {
  @Bindable var model: Model
  @State private var columnScrolled: CGFloat = 0
  @State private var titleBarHeight: CGFloat = 52
  var body: some View {
    // The notch reaches into the column, so a machine's highlight has the same
    // space on both sides.
    HStack(spacing: -NotchedPanel.depth) {
      MachineColumn(model: model, scrolled: $columnScrolled)
        .padding(.top, titleBarHeight)
      VStack(alignment: .leading, spacing: 0) {
        header
        ScrollView {
          MachineDetails(model: model)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Metrics.panelPadding).padding(.leading, 10)
        }
        .defaultScrollAnchor(.top).id(model.selected)
        .transition(.opacity)
        .animation(.easeOut(duration: 0.15), value: model.selected)
      }
      // Scrolled content stays inside the panel instead of drawing under the column.
      .clipShape(panelShape)
      .background(panelShape.fill(Palette.panel).animation(.snappy, value: model.selected))
    }
    .foregroundStyle(Palette.ink)
    .background(Palette.background)
    // The column and the panel run from the top of the window, so the title
    // bar belongs to each rather than spanning both.
    .ignoresSafeArea(.container, edges: .top)
    .onGeometryChange(for: CGFloat.self) {
      $0.safeAreaInsets.top
    } action: {
      if $0 > 0 { titleBarHeight = $0 }
    }
    .inspector(isPresented: $model.isHistoryPresented) {
      HistoryPanel(model: model)
    }
    .navigationTitle(model.selected.isEmpty ? "Menagerie" : model.selected)
    // The panel's header names the machine instead.
    .toolbar(removing: .title)
    .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
    .toolbar {
      // Pinned right: without a title the default placement drifts left, next
      // to the traffic lights.
      ToolbarSpacer(.flexible)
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
  /// The selected machine's name and state, level with the window's controls.
  private var header: some View {
    VStack(alignment: .leading, spacing: 1) {
      Text(model.selected.isEmpty ? "Menagerie" : model.selected).font(.headline)
      if !subtitle.isEmpty {
        Text(subtitle).font(.subheadline).foregroundStyle(Palette.muted)
      }
    }
    .lineLimit(1)
    .padding(.leading, Metrics.panelPadding + 10).padding(.trailing, 64)
    .frame(maxWidth: .infinity, minHeight: titleBarHeight, alignment: .leading)
  }
  private var panelShape: NotchedPanel {
    NotchedPanel(notch: notch, pointing: !model.selected.isEmpty)
  }
  private var subtitle: String {
    guard let machine = model.fleet?.machines[model.selected] else { return "" }
    return machineToolbarSubtitle(machine, report: model.detailsReport(model.selected))
  }
  private var notch: CGFloat {
    titleBarHeight
      + MachineColumn.notch(at: model.fleet?.order.firstIndex(of: model.selected) ?? 0)
      - columnScrolled
  }
}
