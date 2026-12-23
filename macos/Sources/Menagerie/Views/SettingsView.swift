import AppKit
import MenagerieCore
import SwiftUI

struct SettingsView: View {
  var model: Model
  @AppStorage(TerminalGridView.optionAsMetaKey) private var optionAsMeta = false
  @AppStorage("settingsPane") private var pane = SettingsPane.fleet
  @Environment(\.openWindow) private var openWindow
  private var panes: [SettingsPane] {
    SettingsPane.general.filter { pane in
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
      List(selection: Binding(get: { pane }, set: { pane = $0 ?? pane })) {
        ForEach(panes) { Label($0.title, systemImage: $0.icon) }
        Section("Plugins") {
          Label(SettingsPane.plugins.title, systemImage: SettingsPane.plugins.icon)
            .tag(SettingsPane.plugins)
          ForEach(ownPlugins) { plugin in
            PluginLabel(
              plugin: plugin, problem: plugin.info.on && model.live(plugin).problem != nil
            )
            .tag(SettingsPane.plugin(plugin.id))
          }
        }
      }
      .labelStyle(InkIconLabelStyle())
      .frame(minWidth: 215)
      .navigationSplitViewColumnWidth(min: 215, ideal: 215, max: 215)
      .toolbar(removing: .sidebarToggle)
    } detail: {
      Form {
        switch pane {
        case .fleet: fleet
        case .agent: AgentSection(sharing: model.sharing)
        case .iPhones: PhonesSection(model: model)
        case .terminal: terminal
        case .plugins: PluginsSection(model: model)
        case .plugin(let id):
          if let plugin = ownPlugins.first(where: { $0.id == id }) {
            PluginPage(model: model, plugin: plugin).id(id)
          } else {
            // Its folder is gone.
            PluginsSection(model: model)
          }
        }
      }
      .formStyle(.grouped)
      // Untinted, as on a machine's page: sage is for the main action. Switches
      // and the selection have it as the app's accent.
      .buttonStyle(.glass).buttonBorderShape(.capsule)
      .navigationTitle(title)
    }
    .task { await model.readPlugins() }
    .frame(width: 760, height: 500)
  }
  private var ownPlugins: [LocalPlugin] {
    model.plugins.filter { !$0.info.builtIn }
      .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
  }
  private var title: String {
    switch pane {
    case .plugins: "Plugins"
    case .plugin(let id): ownPlugins.first { $0.id == id }?.title ?? "Plugins"
    default: pane.title
    }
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
        Text((model.fleetPath as NSString).abbreviatingWithTildeInPath).truncationMode(.middle)
          .lineLimit(1).textSelection(.enabled)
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
