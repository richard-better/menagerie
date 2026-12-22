import MenagerieCore

extension Model {
  /// The selected machine is this Mac, set up to be read from an agent that is
  /// not running, and the app has one.
  var canStartAgent: Bool {
    guard let machine = fleet?.machines[selected], machine.agent != nil,
      Deployment.isLocal(selected, machine)
    else { return false }
    return sharing.canStart
  }
  func startAgent() async {
    await sharing.run(true)
    if let problem = sharing.problem { error = problem } else { await poll() }
  }
}
