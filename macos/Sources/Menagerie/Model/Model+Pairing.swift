import MenagerieCore

extension Model {
  /// There is a fleet to give an iPhone, and a tailnet to give it over.
  var canPair: Bool { fleet != nil && fleetProblem == nil && Tailnet.executable != nil }
}
