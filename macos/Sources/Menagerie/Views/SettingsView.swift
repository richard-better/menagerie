import AppKit
import MenagerieCore
import SwiftUI

struct SettingsView: View {
  var model: Model
  @AppStorage(TerminalGridView.optionAsMetaKey) private var optionAsMeta = false
  @AppStorage("settingsPane") private var pane = SettingsPane.fleet
  @Environment(\.openWindow) private var openWindow
  private var panes: [SettingsPane] {
    SettingsPane.allCases.filter { pane in
      switch pane {
      case .agent: model.sharing.agent != nil
      // An iPhone follows a fleet file.
      case .iPhones: !model.isOnlyThisMac
      default: true
      }
    }
  }
  var body: some View {
    NavigationSplitView(columnVisibility: .constant(.all)) {
      List(panes, selection: Binding(get: { pane }, set: { pane = $0 ?? pane })) { pane in
        Label(pane.title, systemImage: pane.icon)
      }
      .navigationSplitViewColumnWidth(190)
      .toolbar(removing: .sidebarToggle)
    } detail: {
      Form {
        switch pane {
        case .fleet: fleet
        case .agent: AgentSection(sharing: model.sharing)
        case .iPhones: PhonesSection(model: model)
        case .plugins: PluginsSection(model: model)
        case .terminal: terminal
        }
      }
      .formStyle(.grouped)
      .navigationTitle(pane.title)
    }
    .tint(Palette.tint)
    .frame(width: 720, height: 460)
  }
  @ViewBuilder private var fleet: some View {
    Section {
      LabeledContent {
        if Tailnet.executable != nil {
          Button("Add Machines…") {
            openWindow(id: FleetWindow.id)
            model.focus = .tailnet
          }
        }
      } label: {
        Text(model.singleMachine ? "This Mac only" : "\(model.fleet?.machines.count ?? 0) machines")
        if model.singleMachine {
          Text(
            Tailnet.executable != nil
              ? "Add another to see and sync it from here."
              : "Add another in the fleet file, or install Tailscale to find it.")
        }
      }
    }
    Section {
      LabeledContent("Fleet file") {
        Text(model.fleetPath).truncationMode(.middle).lineLimit(1).textSelection(.enabled)
          .help(model.fleetPath)
      }
      HStack {
        Spacer()
        if !model.isOnlyThisMac { Button("Show in Finder", action: revealFleet) }
        Button(
          model.isOnlyThisMac ? "Create Fleet File…" : "Edit Fleet File…", action: model.editFleet)
      }
    } footer: {
      if model.isOnlyThisMac {
        Text(
          "There is none yet, and this Mac needs none. Create one to add services, a configuration to sync, or other machines."
        ).foregroundStyle(.secondary)
      }
    }
  }
  private var terminal: some View {
    Section {
      Toggle("Use Option as Meta key", isOn: $optionAsMeta)
    } footer: {
      Text(
        "When on, Option sends Escape before the key, for shell and editor shortcuts. When off, Option types your keyboard layout's characters, such as @ or {."
      ).foregroundStyle(.secondary)
    }
  }
  private func revealFleet() {
    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: model.fleetPath)])
  }
}
