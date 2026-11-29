import MenagerieCore
import SwiftUI

/// The fleet window: the machines in a column down the left, the selected
/// machine in the panel beside it, pointed at by its notch. A focused view
/// (history, terminal or a sync's log) hides the column until Back.
struct FleetView: View {
  @Bindable var model: Model
  @Environment(\.openWindow) private var openWindow
  @State private var columnScrolled: CGFloat = 0
  @State private var topInset: CGFloat = 0
  /// The app's appearance, which the window returns to after a dark focused view.
  @State private var appScheme: ColorScheme = .light
  var body: some View {
    NavigationSplitView(columnVisibility: columnVisibility) {
      MachineColumn(model: model, scrolled: $columnScrolled)
        .navigationSplitViewColumnWidth(
          min: MachineColumn.width, ideal: MachineColumn.width, max: MachineColumn.width
        )
        .toolbar(removing: .sidebarToggle)
        .background(SeamlessSplit())
    } detail: {
      content
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onGeometryChange(for: CGFloat.self) {
          $0.safeAreaInsets.top
        } action: {
          topInset = $0
        }
        // Scrolled content stays inside the panel instead of drawing under the column.
        .mask { panelShape.ignoresSafeArea(edges: .top) }
        .background {
          // The column's colour shows around the notch, so the panel points into it.
          ZStack {
            Palette.background
            panelShape.fill(Palette.panel).animation(.snappy, value: model.selected)
          }
          // Up under the toolbar, but not under the column, which would hide the notch.
          .ignoresSafeArea(edges: .top)
        }
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .foregroundStyle(Palette.ink)
        .navigationTitle(title)
        .navigationSubtitle(subtitle)
        .toolbar {
          MachineToolbar(
            model: model, openTerminal: openTerminal, openTerminalWindow: openTerminalWindow)
        }
    }
    .navigationSplitViewStyle(.balanced)
    // The terminal and the log run dark up to the top of the window, so the
    // window, toolbar included, turns dark with them.
    // Back to the app's own scheme by name: nil would leave the window dark.
    .preferredColorScheme(isDark ? .dark : appScheme)
    .onReceive(NSApp.publisher(for: \.effectiveAppearance)) {
      appScheme = $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? .dark : .light
    }
    .animation(.snappy, value: model.focus)
    .background(Palette.background)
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
  /// The column shows with the fleet and hides behind a focused view.
  private var columnVisibility: Binding<NavigationSplitViewVisibility> {
    Binding {
      model.focus == nil ? .all : .detailOnly
    } set: { _ in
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
      SyncLog(job: model.jobs[model.selected]).transition(.opacity)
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
  private var isDark: Bool { model.focus == .terminal || model.focus == .sync }
  private var title: String {
    switch model.focus {
    case .history: "History"
    case .terminal: "Terminal"
    case .sync: model.jobs[model.selected]?.action == .rollback ? "Roll Back" : "Sync"
    case nil: model.selected.isEmpty ? "Menagerie" : model.selected
    }
  }
  private var subtitle: String {
    if model.focus == .sync, let job = model.jobs[model.selected] {
      return "\(model.selected) · \(JobState.words(job))"
    }
    if model.focus != nil { return model.selected }
    guard let machine = model.fleet?.machines[model.selected] else { return "" }
    return machineToolbarSubtitle(machine, report: model.detailsReport(model.selected))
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
    topInset + MachineColumn.notch(at: model.fleet?.order.firstIndex(of: model.selected) ?? 0)
      - columnScrolled
  }
}
