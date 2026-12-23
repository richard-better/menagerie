import AppKit
import MenagerieCore
import SwiftUI

/// Settings: this Mac's plugins, which are turned on here, and what other
/// machines report of theirs, which are turned on there.
struct PluginsSection: View {
  var model: Model
  @State private var copied = false
  @State private var asking: LocalPlugin?
  var body: some View {
    Section {
      LabeledContent {
        Button(copied ? "Copied" : "Copy Prompt", action: copyPrompt).disabled(guide == nil)
      } label: {
        Text("Make a plugin")
        Text("Paste the prompt into a coding agent and say what you want to see.")
      }
      LabeledContent("This Mac’s plugins") { Button("Show in Finder", action: showFolder) }
    } footer: {
      if let problem = model.pluginProblem {
        Text(problem).foregroundStyle(Palette.amber).textSelection(.enabled)
      }
    }
    .task { await model.readPlugins() }
    Section("This Mac") {
      ForEach(model.plugins) { plugin in
        PluginRow(
          plugin: live(plugin),
          isOn: Binding(
            get: { plugin.info.on },
            set: { on in
              if on, !plugin.info.builtIn {
                asking = plugin
              } else {
                Task { await model.turn(plugin, on: on) }
              }
            }))
        PluginSettings(model: model, plugin: plugin)
      }
      ForEach(syncs, id: \.id) { sync in
        LabeledContent {
        } label: {
          Text(sync.id)
          Text("Built in · Syncs \(sync.machines.formatted(.list(type: .and)))")
        }
      }
    }
    .confirmationDialog(
      "Turn on “\(asking?.id ?? "")”?",
      isPresented: Binding {
        asking != nil
      } set: { _ in
        asking = nil
      },
      presenting: asking
    ) { plugin in
      Button("Turn On") { Task { await model.turn(plugin, on: true) } }
      Button("Show Files") { show(plugin) }
    } message: { plugin in
      Text(warning(plugin))
    }
    ForEach(others, id: \.name) { machine in
      Section {
        ForEach(machine.plugins) { PluginRow(plugin: $0, isOn: nil) }
      } header: {
        Text(machine.name)
      } footer: {
        if machine.plugins.contains(where: { !$0.on }) {
          Text("Turn one on there: menagerie-agent --turn-on-plugin and its name says how.")
            .foregroundStyle(.secondary).textSelection(.enabled)
        }
      }
    }
  }
  private var local: String? {
    model.fleet?.order.first { name in
      model.fleet?.machines[name].map { Deployment.isLocal(name, $0) } ?? false
    }
  }
  /// The plugin with how it is doing, which the running agent knows.
  private func live(_ plugin: LocalPlugin) -> CustomReadings.Plugin {
    var info = plugin.info
    guard info.on, info.runs else { return info }
    // Settings turns it on for whichever agent runs here, which can be one that
    // Home Manager installed and that knows nothing of plugins.
    guard let local, let live = model.observations[local], live.freshReport() != nil else {
      info.problem = info.problem ?? "No agent is running on this Mac, so it does not run."
      return info
    }
    guard let running = live.readings?.plugins else {
      info.problem =
        info.problem ?? "The agent running on this Mac is too old for plugins, so it does not run."
      return info
    }
    info.problem = info.problem ?? running.first { $0.id == plugin.id }?.problem
    return info
  }
  /// Menagerie's own ways to sync that the fleet uses.
  private var syncs: [(id: String, machines: [String])] {
    SyncPlugin.builtIn.keys.sorted().compactMap { id in
      let machines = (model.fleet?.order ?? []).filter {
        model.fleet?.machines[$0]?.sync?.preset.rawValue == id
      }
      return machines.isEmpty ? nil : (id, machines)
    }
  }
  private var others: [(name: String, plugins: [CustomReadings.Plugin])] {
    (model.fleet?.order ?? []).compactMap { name in
      guard name != local, let live = model.observations[name], live.freshReport() != nil,
        let plugins = live.readings?.plugins, !plugins.isEmpty
      else { return nil }
      return (name, plugins)
    }
  }
  private func warning(_ plugin: LocalPlugin) -> String {
    var does: [String] = []
    if plugin.info.runs { does.append("It runs on this Mac with everything your account can do.") }
    if let sync = plugin.sync {
      does.append(
        "It changes the machines you sync with it" + (sync.root ? ", as root." : "."))
    }
    let commands = [plugin.run].compactMap(\.self) + (plugin.sync?.apply ?? [])
    does.append(commands.map(shown).joined(separator: "\n"))
    if !plugin.settings.isEmpty {
      does.append(
        "You can change these later without being asked again: "
          + plugin.settings.map(\.label).formatted(.list(type: .and)) + ".")
    }
    does.append("Look at its files first. If they change, it turns off until you turn it on again.")
    return does.joined(separator: "\n\n")
  }
  /// A command with its words told apart.
  private func shown(_ words: [String]) -> String {
    words.map { word in
      word.wholeMatch(of: /[A-Za-z0-9_.\/:@%+,={}-]+/) == nil ? shellQuote(word) : word
    }.joined(separator: " ")
  }
  private var guide: URL? { Bundle.main.url(forResource: "extending", withExtension: "md") }
  private func show(_ plugin: LocalPlugin) {
    NSWorkspace.shared.open(URL(fileURLWithPath: LocalPlugins.folder + "/" + plugin.id))
  }
  private func showFolder() {
    do {
      try FileManager.default.createDirectory(
        atPath: LocalPlugins.folder, withIntermediateDirectories: true)
      NSWorkspace.shared.open(URL(fileURLWithPath: LocalPlugins.folder))
    } catch {
      model.pluginProblem = error.localizedDescription
    }
  }
  private func copyPrompt() {
    guard let guide else { return }
    let agent = Bundle.main.bundleURL.appending(path: "Contents/MacOS/menagerie-agent").path
    NSPasteboard.general.clearContents()
    copied = NSPasteboard.general.setString(
      """
      Write a Menagerie plugin for this Mac. Read \(guide.path) first and follow it; it is \
      all you need. Check your work with: "\(agent)" --check-plugin <folder>
      Do not turn the plugin on: I look at it first and do that in Settings.

      What I want: 
      """, forType: .string)
  }
}
