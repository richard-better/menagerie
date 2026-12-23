import Foundation
import MenagerieCore

extension Model {
  func addToFleet(_ peer: Tailnet.Peer) async {
    guard addingPeer == nil else { return }
    addingPeer = peer.id
    defer { addingPeer = nil }
    error = nil
    let path = fleetPath
    do {
      try await Task.detached { try peer.add(to: path) }.value
      let presenting = showsTailnet
      await reload()
      if presenting && focus == nil { focus = .tailnet }
    } catch {
      self.error =
        "Couldn’t add \(peer.name). \((error as? FleetError)?.description ?? error.localizedDescription)"
    }
  }

  /// Follows Tailscale while something shows it. The popover does with no
  /// window open.
  func watchTailnet(every interval: Duration = .seconds(15)) async {
    while !Task.isCancelled {
      await lookAtTailnet()
      try? await Task.sleep(for: interval)
    }
  }
  func lookAtTailnet() async {
    guard shouldReadTailnet else { return }
    let result = await Task.detached { [readTailnet] in Result { try readTailnet() } }.value
    guard !Task.isCancelled else { return }
    switch result {
    case .success(let value):
      inventory = value
      discoveryProblem = nil
    case .failure(let error):
      inventory = nil
      discoveryProblem = (error as? FleetError)?.description ?? "Couldn’t read Tailscale status."
    }
  }

  func discoveredPeer(_ machine: Machine) -> Tailnet.Peer? {
    guard let id = machine.tailscale else { return nil }
    return inventory?.peers.first { $0.id == id }
  }
}
