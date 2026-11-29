import MenagerieCore
import SwiftUI

/// The fleet window: the machines in a column down the left, the selected
/// machine in the panel beside it, pointed at by its notch. A focused view
/// (history, terminal or a sync's log) takes the whole window until Back.
struct FleetView: View {
  @Bindable var model: Model
  @Environment(\.openWindow) private var openWindow
  @State private var columnScrolled: CGFloat = 0
  /// The header's height, level with the traffic lights.
  static let headerHeight: CGFloat = 52
  /// Room for the traffic lights when the column is not there to hold them.
  static let trafficLightsWidth: CGFloat = 78
  var body: some View {
    // The notch reaches into the column, so a machine's highlight has the same
    // space on both sides.
    HStack(spacing: model.focus == nil ? -NotchedPanel.depth : 0) {
      if model.focus == nil {
        MachineColumn(model: model, scrolled: $columnScrolled)
          .padding(.top, Self.headerHeight)
          .transition(.move(edge: .leading).combined(with: .opacity))
      }
      VStack(alignment: .leading, spacing: 0) {
        MachineHeader(
          model: model, openTerminal: openTerminal, openTerminalWindow: openTerminalWindow
        )
        .padding(
          .leading,
          model.focus == nil
            ? Metrics.panelPadding + NotchedPanel.depth : Self.trafficLightsWidth + 8
        )
        .padding(.trailing, Metrics.panelPadding)
        .frame(maxWidth: .infinity, minHeight: Self.headerHeight, alignment: .leading)
        content
      }
      // Scrolled content stays inside the panel instead of drawing under the column.
      .clipShape(panelShape)
      .background(panelShape.fill(Palette.panel).animation(.snappy, value: model.selected))
    }
    .animation(.snappy, value: model.focus)
    .foregroundStyle(Palette.ink)
    .background(Palette.background)
    // The column and the panel run from the top of the window, so the title
    // bar belongs to each rather than spanning both.
    .ignoresSafeArea(.container, edges: .top)
    .navigationTitle(model.selected.isEmpty ? "Menagerie" : model.selected)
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
  @ViewBuilder private var content: some View {
    switch model.focus {
    case .history:
      HistoryPanel(model: model).padding(.horizontal, Metrics.panelPadding)
        .transition(.opacity)
    case .terminal:
      PanelTerminal(model: model, name: model.selected).transition(.opacity)
    case .sync:
      SyncLog(job: model.jobs[model.selected])
        .padding(.horizontal, Metrics.panelPadding).padding(.bottom, Metrics.panelPadding)
        .transition(.opacity)
    case nil:
      ScrollView {
        MachineDetails(model: model)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(Metrics.panelPadding).padding(.leading, NotchedPanel.depth)
      }
      .defaultScrollAnchor(.top).id(model.selected)
      .transition(.opacity)
      .animation(.easeOut(duration: 0.15), value: model.selected)
    }
  }
  /// The terminal in focus, or its own window when it already has one.
  private func openTerminal() {
    if model.detachedTerminals.contains(model.selected) {
      openWindow(id: TerminalWindow.id, value: model.selected)
    } else if model.canOpenTerminal {
      model.focus = .terminal
    }
  }
  private func openTerminalWindow() {
    let name = model.selected
    guard model.canOpenTerminal else { return }
    // Out of the panel first: the shell's view lives in one window at a time.
    if model.focus == .terminal { model.focus = nil }
    Task { @MainActor in openWindow(id: TerminalWindow.id, value: name) }
  }
  private var panelShape: NotchedPanel {
    NotchedPanel(notch: notch, pointing: model.focus == nil && !model.selected.isEmpty)
  }
  private var notch: CGFloat {
    Self.headerHeight
      + MachineColumn.notch(at: model.fleet?.order.firstIndex(of: model.selected) ?? 0)
      - columnScrolled
  }
}
