import AppKit
import MenagerieCore
import SwiftUI

/// Settings: one of this Mac's plugins, with its switch, what it says now, what
/// can be set and what it runs.
struct PluginPage: View {
  var model: Model
  var plugin: LocalPlugin
  /// The plugin as it was when its switch was pressed: what the question shows is
  /// what is approved, even if its files change while it is open.
  @State private var asking: LocalPlugin?
  var body: some View {
    let live = model.live(plugin)
    Section {
      Toggle(
        isOn: Binding(
          get: { plugin.info.on },
          set: { on in
            if on { asking = plugin } else { Task { await model.turn(plugin, on: false) } }
          })
      ) {
        Label {
          Text(plugin.title)
          if let description = plugin.description { Text(description) }
        } icon: {
          Image(systemName: PluginLabel.symbol(plugin))
        }
      }
    } footer: {
      if let problem = model.pluginProblem ?? live.problem {
        Text(problem).foregroundStyle(Palette.amber).textSelection(.enabled)
      } else if plugin.info.changed {
        Text("Its files changed after you turned it on, so it is off until you turn it on again.")
          .foregroundStyle(Palette.amber)
      }
    }
    // By its folder, which is checked, and not only by what it calls itself.
    .confirmationDialog(
      "Turn on “\(asking?.id ?? "")”?",
      isPresented: Binding {
        asking != nil
      } set: {
        if !$0 { asking = nil }
      }, presenting: asking
    ) { shown in
      Button("Turn On") { Task { await model.turn(shown, on: true) } }
      Button("Show Files", action: showFiles)
    } message: { shown in
      Text(warning(shown))
    }
    if !lines.isEmpty {
      Section("Now") {
        ForEach(lines) { line in
          LabeledContent(line.label) {
            Text(line.value).foregroundStyle(line.needsAttention ? Palette.amber : Palette.muted)
          }
        }
      }
    }
    if let choice = plugin.choicePlugin {
      Section(choice.definition.title) {
        ChoiceRows(
          model: model, plugin: choice, subjects: model.choices[choice.id]?.list?.subjects ?? [])
      }
      .task(id: choice) { await model.readChoices([choice.id], again: true) }
    }
    if !plugin.settings.isEmpty || plugin.choice != nil {
      Section("Settings") {
        if plugin.choice != nil {
          Picker(
            "Machine",
            selection: Binding(
              get: { plugin.machine }, set: { set(machine: $0) })
          ) {
            if plugin.machine == nil { Text("Choose…").tag(String?.none) }
            ForEach(reachable, id: \.self) { Text($0).tag(Optional($0)) }
          }
        }
        PluginSettings(model: model, plugin: plugin)
      }
    }
    Section("What It Does") {
      if let runs = PluginRow.schedule(plugin.info) { LabeledContent("Runs", value: runs) }
      if plugin.sync != nil {
        LabeledContent(
          "Syncs",
          value: machines.isEmpty
            ? "No machine yet: use preset: \(plugin.id) in the fleet file"
            : machines.formatted(.list(type: .and)))
      }
      if !commands(plugin).isEmpty {
        Text(commands(plugin)).font(.callout.monospaced()).textSelection(.enabled)
      }
      LabeledContent(plugin.id) { Button("Show Files", action: showFiles) }
    }
  }
  private var lines: [CustomReadings.Line] {
    guard plugin.info.on, let live = model.localReport, live.freshReport() != nil else { return [] }
    return live.readings?.lines(of: plugin.id) ?? []
  }
  /// Machines a command can run on, and the one set even if it is none of them.
  private var reachable: [String] {
    let names = (model.fleet?.order ?? []).filter { name in
      model.fleet?.machines[name].map { $0.ssh != nil || Deployment.isLocal(name, $0) } ?? false
    }
    return names + [plugin.machine].compactMap(\.self).filter { !names.contains($0) }
  }
  private func set(machine: String?) {
    guard let machine else { return }
    Task { await model.set(plugin, "machine", to: machine) }
  }
  private var machines: [String] {
    (model.fleet?.order ?? []).filter {
      model.fleet?.machines[$0]?.sync?.preset.rawValue == plugin.id
    }
  }
  private func commands(_ plugin: LocalPlugin) -> String {
    ([plugin.run].compactMap(\.self) + (plugin.sync?.apply ?? [])
      + [plugin.choice?.list, plugin.choice?.set].compactMap(\.self)).map(shown)
      .joined(separator: "\n")
  }
  private func showFiles() {
    // Shown in Finder, never opened: a folder can be made to run when opened.
    NSWorkspace.shared.activateFileViewerSelecting([
      URL(fileURLWithPath: LocalPlugins.folder + "/" + plugin.id)
    ])
  }
  private func warning(_ plugin: LocalPlugin) -> String {
    var does: [String] = []
    if plugin.title != plugin.id { does.append("It calls itself “\(plugin.title)”.") }
    if plugin.info.runs { does.append("It runs on this Mac with everything your account can do.") }
    if let sync = plugin.sync {
      does.append(
        "It changes the machines you sync with it" + (sync.root ? ", as root." : "."))
    }
    if plugin.choice != nil {
      does.append(
        "It asks the machine you pick what there is, whenever you look, and changes it when you choose."
      )
    }
    does.append(commands(plugin))
    let settings = (plugin.choice == nil ? [] : ["Machine"]) + plugin.settings.map(\.label)
    if !settings.isEmpty {
      does.append(
        "You can change these later without being asked again: "
          + settings.formatted(.list(type: .and)) + ".")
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
}
