import Foundation
import MenagerieCore

extension Model {
  /// The owner's choices that are turned on and have all they need.
  var choicePlugins: [ChoicePlugin] { plugins.compactMap(\.choicePlugin) }

  /// What can be chosen for the machine `name`. Each device's is on its own page,
  /// not on that of the machine that makes it so; Settings has them all.
  func offers(on name: String) -> [(plugin: ChoicePlugin, subject: ChoiceList.Subject)] {
    choicePlugins.compactMap { plugin in
      own(name, in: choices[plugin].list).map { (plugin, $0) }
    }
  }
  /// Tailscale says who is who. Where it does not, a name will do.
  private func own(_ name: String, in list: ChoiceList?) -> ChoiceList.Subject? {
    if let peer = fleet?.machines[name].flatMap(discoveredPeer) {
      return list?.subject(at: [peer.address].compactMap(\.self))
    }
    return list?.subject(called: name)
  }

  func readChoices(_ ids: [String]? = nil, again: Bool = false) async {
    await choices.read(
      choicePlugins.filter { ids?.contains($0.id) ?? true }, again: again, ask: askChoice)
  }
  func choose(_ option: String, for subject: String, _ plugin: ChoicePlugin) async {
    await choices.choose(
      option, for: subject, plugin,
      current: {
        await readPlugins()
        return choicePlugins
      }, ask: askChoice)
  }
  private func askChoice(
    _ request: ChoiceRequest, _ plugin: ChoicePlugin
  ) async throws -> ChoiceList {
    try await makeChoiceRunner(plugin, fleet ?? .empty)(request, plugin)
  }
}
