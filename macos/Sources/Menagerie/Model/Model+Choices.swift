import Foundation
import MenagerieCore

/// What a choice offers now, as the app last read it.
struct ChoiceState: Equatable {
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
      let all = choices[plugin.id]?.list?.subjects ?? []
      let mine = plugin.machine == name ? all : all.filter { matches($0, machine: name) }
      return mine.isEmpty && plugin.machine != name ? nil : (plugin, mine)
    }
  }
  private func matches(_ subject: ChoiceList.Subject, machine name: String) -> Bool {
    if subject.label.caseInsensitiveCompare(name) == .orderedSame { return true }
    return fleet?.machines[name].flatMap(discoveredPeer)?.address == subject.id
  }

  /// Reads what there is to choose, unless that was done a moment ago. Only what
  /// is on screen asks: each time is a connection to the machine.
  func readChoices(_ ids: [String]? = nil, again: Bool = false) async {
    for plugin in choicePlugins where ids?.contains(plugin.id) ?? true {
      let state = choices[plugin.id, default: ChoiceState()]
      let recent = state.read.map { Date.now.timeIntervalSince($0) < 60 } ?? false
      guard !state.reading, state.changing == nil, again || !recent else { continue }
      choices[plugin.id, default: ChoiceState()].reading = true
      await update(plugin) { try await $0.list(plugin) }
      choices[plugin.id]?.reading = false
    }
  }
  func choose(_ option: String, for subject: String, _ plugin: ChoicePlugin) async {
    guard choices[plugin.id]?.changing == nil else { return }
    choices[plugin.id, default: ChoiceState()].changing = subject
    // As it is now, or not at all: it may have been turned off or edited.
    await readPlugins()
    guard let plugin = choicePlugins.first(where: { $0.id == plugin.id }) else {
      choices[plugin.id] = nil
      return
    }
    await update(plugin) { try await $0.choose(option, for: subject, plugin) }
    let now = choices[plugin.id]?.list?.subjects.first { $0.id == subject }?.option
    if choices[plugin.id]?.problem == nil, now != option {
      choices[plugin.id]?.problem = "It did not change."
    }
    choices[plugin.id]?.changing = nil
  }
  private func update(
    _ plugin: ChoicePlugin, _ ask: (ChoiceRunner) async throws -> ChoiceList
  ) async {
    do {
      let runner = try makeChoiceRunner(plugin, fleet ?? .empty)
      let list = try await ask(runner)
      choices[plugin.id, default: ChoiceState()].list = list
      choices[plugin.id]?.problem = nil
    } catch {
      choices[plugin.id, default: ChoiceState()].problem =
        (error as? FleetError)?.description ?? error.localizedDescription
    }
    choices[plugin.id]?.read = .now
  }
}
