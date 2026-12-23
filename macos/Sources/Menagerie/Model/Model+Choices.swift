import Foundation
import MenagerieCore

/// What a choice offers now, as the app last read it.
struct ChoiceState: Equatable {
  /// What `list` came from. Another machine's or another setting's says nothing
  /// of this one's.
  var plugin: ChoicePlugin?
  var list: ChoiceList?
  var problem: String?
  var read: Date?
  /// The subject being changed, while it is.
  var changing: String?
  var reading = false
}

extension Model {
  /// The owner's choices that are turned on and have all they need.
  var choicePlugins: [ChoicePlugin] { plugins.compactMap(\.choicePlugin) }

  /// Those to show with `name`, and for whom: all on the machine that makes the
  /// choice, and on another only its own.
  func offers(on name: String) -> [(plugin: ChoicePlugin, subjects: [ChoiceList.Subject])] {
    choicePlugins.compactMap { plugin in
      let all = choice(plugin).list?.subjects ?? []
      let mine = plugin.machine == name ? all : own(name, of: all)
      return mine.isEmpty && plugin.machine != name ? nil : (plugin, mine)
    }
  }
  /// The state of `plugin` as it is set now.
  func choice(_ plugin: ChoicePlugin) -> ChoiceState {
    choices[plugin.id].flatMap { $0.plugin == plugin ? $0 : nil } ?? ChoiceState(plugin: plugin)
  }
  /// Those of `subjects` that are the machine `name`. Tailscale says who is who.
  /// Where it does not, a name will do, if only one has it.
  private func own(_ name: String, of subjects: [ChoiceList.Subject]) -> [ChoiceList.Subject] {
    if let peer = fleet?.machines[name].flatMap(discoveredPeer) {
      return subjects.filter { $0.id == peer.address }
    }
    let named = subjects.filter { $0.label.caseInsensitiveCompare(name) == .orderedSame }
    return named.count == 1 ? named : []
  }

  /// Reads what there is to choose, unless that was done a moment ago. Only what
  /// is on screen asks: each time is a connection to the machine.
  func readChoices(_ ids: [String]? = nil, again: Bool = false) async {
    for plugin in choicePlugins where ids?.contains(plugin.id) ?? true {
      var state = choice(plugin)
      let recent = state.read.map { Date.now.timeIntervalSince($0) < 60 } ?? false
      guard !state.reading, state.changing == nil, again || !recent else { continue }
      state.reading = true
      choices[plugin.id] = state
      await update(plugin) { try await $0.list(plugin) }
    }
  }
  /// Sets `option` for `subject`, if both are what the owner was looking at and
  /// the plugin is still the one they turned on, set as it was.
  func choose(_ option: String, for subject: String, _ plugin: ChoicePlugin) async {
    var state = choice(plugin)
    guard state.changing == nil, let list = state.list,
      list.options.contains(where: { $0.id == option }),
      list.subjects.contains(where: { $0.id == subject })
    else { return }
    state.changing = subject
    choices[plugin.id] = state
    await readPlugins()
    guard choicePlugins.contains(plugin) else {
      choices[plugin.id] = nil
      await readChoices([plugin.id])
      return
    }
    await update(plugin) { try await $0.choose(option, for: subject, plugin) }
    let now = choice(plugin)
    if now.problem == nil, now.list?.subjects.first(where: { $0.id == subject })?.option != option {
      choices[plugin.id]?.problem = "It did not change."
    }
  }
  private func update(
    _ plugin: ChoicePlugin, _ ask: (ChoiceRunner) async throws -> ChoiceList
  ) async {
    var state = ChoiceState(plugin: plugin, list: choice(plugin).list, read: .now)
    do {
      state.list = try await ask(makeChoiceRunner(plugin, fleet ?? .empty))
    } catch {
      state.problem = (error as? FleetError)?.description ?? error.localizedDescription
    }
    // Set to something else while it was asked: that has its own to show.
    if choices[plugin.id]?.plugin == plugin { choices[plugin.id] = state }
  }
}
