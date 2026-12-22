import MenagerieCore
import ScreenKit

extension Model {
  /// Where the selected machine shares its screen, once it has answered there.
  var screenAddress: ScreenAddress? { screenAddresses[selected] }

  /// Asks the selected machine whether it shares its screen. This Mac's own
  /// would only show itself.
  func findScreen() async {
    let name = selected
    guard let machine = fleet?.machines[name], !Deployment.isLocal(name, machine),
      let address = ScreenAddress(machine, name: name)
    else { return }
    let answers = await address.answers()
    guard !Task.isCancelled else { return }
    screenAddresses[name] = answers ? address : nil
  }
  func showScreen() {
    guard let address = screenAddress else { return }
    let connection = ScreenConnection(machine: selected, address: address)
    screen = connection
    focus = .screen
    connection.start()
  }
}
