import FleetKit
import Foundation

extension FleetStore {
  typealias Offer = (plugin: ChoicePlugin, subject: ChoiceList.Subject)

  /// What can be chosen for this iPhone.
  var ownOffers: [Offer] {
    choicePlugins.compactMap { plugin in
      choices[plugin].list?.subject(at: ownAddresses).map { (plugin, $0) }
    }
  }
  /// What can be chosen for the machine `name`, which the fleet file knows by
  /// name only. This iPhone is no machine of the fleet, whatever it is called.
  func offers(on name: String) -> [Offer] {
    choicePlugins.compactMap { plugin in
      guard let subject = choices[plugin].list?.subject(called: name),
        !ownAddresses.contains(subject.id)
      else { return nil }
      return (plugin, subject)
    }
  }
  /// Choices whose machine has not answered yet, and why.
  var unansweredChoices: [(plugin: ChoicePlugin, problem: String)] {
    choicePlugins.compactMap { plugin in
      let state = choices[plugin]
      return state.list == nil ? state.problem.map { (plugin, $0) } : nil
    }
  }
}
