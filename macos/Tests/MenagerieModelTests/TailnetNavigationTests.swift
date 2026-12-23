import Foundation
import Testing

@testable import Menagerie
@testable import MenagerieCore

@MainActor @Test func tailnetNavigationPreservesFleetSelection() throws {
  let model = Model()
  model.fleetProblem = .missing
  #expect(model.showsTailnet == (Tailnet.executable != nil))
  model.fleetProblem = .invalid("bad file")
  #expect(!model.showsTailnet)
  model.fleet = try Fleet.parse("version: 1\nmachines:\n  studio: {}")
  model.selected = "studio"
  model.focus = .tailnet
  #expect(model.showsTailnet)
  model.focus = .peerShell(TerminalID("other"), "studio")
  #expect(model.isShell)
  model.goBack()
  #expect(model.showsTailnet)
  model.goBack()
  #expect(model.focus == nil)
  #expect(model.selected == "studio")
}

@MainActor @Test func addingPeersKeepsDiscoveryOpenAndReloadsTheFleet() async throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  let model = Model(path: folder.appendingPathComponent("fleet.yaml").path)
  let inventory = try Tailnet(
    data: Data(
      """
      {"BackendState":"Running","Peer":{"a":{"ID":"123","HostName":"lab","OS":"linux",
        "Online":true,"TailscaleIPs":["100.70.0.1"]}}}
      """.utf8))
  model.inventory = inventory
  model.focus = .tailnet
  let peer = try #require(inventory.peers.first)
  await model.addToFleet(peer)
  #expect(model.error == nil)
  #expect(model.showsTailnet)
  let added = try #require(peer.configuredName(in: model.fleet))
  #expect(model.status(added) == .online)
  await model.addToFleet(peer)
  #expect(model.fleet?.order.count == 2)
  model.goBack()
  #expect(model.shouldReadTailnet)
}

@MainActor @Test func tailscaleStatusIsFollowedWithNoWindow() async throws {
  func inventory(online: Bool) throws -> Tailnet {
    try Tailnet(
      data: Data(
        """
        {"BackendState":"Running","Peer":{"a":{"ID":"1","HostName":"lab","OS":"linux",
          "Online":\(online),"TailscaleIPs":["100.70.0.1"]}}}
        """.utf8))
  }
  let model = Model()
  model.fleet = try Fleet.parse("version: 1\nmachines:\n  lab: { tailscale: '1' }")
  model.inventory = try inventory(online: true)
  #expect(model.status("lab") == .online)
  let after = try inventory(online: false)
  model.readTailnet = { after }
  let watch = Task { await model.watchTailnet(every: .milliseconds(5)) }
  defer { watch.cancel() }
  for _ in 0..<400 where model.status("lab") != .offline {
    try await Task.sleep(for: .milliseconds(5))
  }
  #expect(model.status("lab") == .offline)
}
