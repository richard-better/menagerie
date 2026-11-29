import MenagerieCore
import SwiftUI

/// The panel's header, level with the traffic lights. Over the details it names
/// the machine and holds its actions; over a focused view it holds only the
/// way back and what is in focus.
struct MachineHeader: View {
  @Bindable var model: Model
  var openTerminal: () -> Void
  var openTerminalWindow: () -> Void
  var body: some View {
    HStack(spacing: 12) {
      if let focus = model.focus {
        Button("Back", systemImage: "chevron.left") { model.focus = nil }
          .labelStyle(.iconOnly).buttonStyle(.glass).buttonBorderShape(.circle)
          .controlSize(.large)
          .help("Back to \(model.selected)")
          // Escape belongs to the shell while the terminal is in focus.
          .keyboardShortcut(focus == .terminal ? nil : .cancelAction)
        title(focusTitle(focus), detail: model.selected)
        Spacer(minLength: 0)
      } else {
        title(model.selected.isEmpty ? "Menagerie" : model.selected, detail: subtitle)
        Spacer(minLength: 0)
        if model.fleet?.machines[model.selected] != nil { actions }
      }
    }
  }
  private func title(_ title: String, detail: String) -> some View {
    VStack(alignment: .leading, spacing: 1) {
      Text(title).font(.headline)
      if !detail.isEmpty {
        Text(detail).font(.subheadline).foregroundStyle(Palette.muted)
      }
    }
    .lineLimit(1)
  }
  /// The drift beside the Sync it calls for, the views a machine opens into,
  /// and the rarer actions.
  private var actions: some View {
    let status = model.status(model.selected)
    let job = model.jobs[model.selected]
    return GlassEffectContainer {
      HStack(spacing: 8) {
        if let drift = driftDescription(status) {
          Text(status.label).font(.title3).monospacedDigit()
            .foregroundStyle(Palette.amber).help(drift).accessibilityLabel(drift)
            .padding(.trailing, 4)
        }
        Button("Terminal", systemImage: "terminal", action: openTerminal)
          .disabled(!model.canOpenTerminal)
          .help("Open a shell on \(model.selected)")
          .contextMenu {
            Button("Open in New Window", action: openTerminalWindow)
              .disabled(!model.canOpenTerminal)
          }
        Button("History", systemImage: "clock.arrow.trianglehead.counterclockwise.rotate.90") {
          model.focus = .history
        }
        .help("Show the checkout's history and where each machine is")
        Menu("More", systemImage: "ellipsis") {
          Button("Roll Back…", systemImage: "arrow.uturn.backward") {
            model.requestRollback(model.selected)
          }
          .disabled(!model.canDeploySelected)
        }
        .menuIndicator(.hidden).fixedSize()
        .disabled(model.fleet?.machines[model.selected]?.sync == nil)
        if job?.running == true {
          Button {
            model.focus = .sync
          } label: {
            HStack(spacing: 6) {
              ProgressView().controlSize(.small)
              Text(job?.action == .rollback ? "Rolling Back" : "Syncing")
            }
          }
          .buttonStyle(.glassProminent).tint(Palette.tint).buttonBorderShape(.capsule)
          .help("Show the log")
        } else {
          Button("Sync", systemImage: "arrow.trianglehead.2.clockwise", action: model.syncSelected)
            .buttonStyle(.glassProminent).tint(Palette.tint).labelStyle(.titleAndIcon)
            .buttonBorderShape(.capsule)
            .disabled(!model.canDeploySelected)
            .help("Build and switch to your checkout")
        }
      }
      .labelStyle(.iconOnly).buttonStyle(.glass).buttonBorderShape(.circle)
      .controlSize(.large)
    }
  }
  private func focusTitle(_ focus: Model.Focus) -> String {
    switch focus {
    case .history: "History"
    case .terminal: "Terminal"
    case .sync: model.jobs[model.selected]?.action == .rollback ? "Roll Back" : "Sync"
    }
  }
  private var subtitle: String {
    guard let machine = model.fleet?.machines[model.selected] else { return "" }
    return machineToolbarSubtitle(machine, report: model.detailsReport(model.selected))
  }
}
