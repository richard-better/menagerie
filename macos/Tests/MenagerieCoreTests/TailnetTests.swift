import Foundation
import Testing

@testable import MenagerieCore

@Test func tailnetInventory() throws {
  let data = Data(
    """
    {"BackendState":"Running","Self":{"HostName":"local"},"Peer":{
      "a":{"ID":"1","Online":false,"HostName":"archive","TailscaleIPs":["100.70.0.1"]},
      "b":{"ID":"2","Online":true,"HostName":"-oBad","DNSName":"studio.example.ts.net.",
        "OS":"macOS","TailscaleIPs":["fd7a:115c:a1e0::2","100.70.0.2"]},
      "c":{"Online":true,"TailscaleIPs":["127.0.0.1","-oBad"]},
      "d":{"HostName":"vault","TailscaleIPs":["fd7a:115c:a1e0::4"]}
    }}
    """.utf8)
  let peers = try Tailnet(data: data).peers
  #expect(peers.map(\.name) == ["archive", "studio", "vault"])
  let studio = try #require(peers.first { $0.name == "studio" })
  #expect(studio.dns == "studio.example.ts.net")
  #expect(studio.shell(user: "me")?.arguments == ["-tt", "-l", "me", "--", "100.70.0.2"])
  #expect(studio.shell(user: "")?.arguments == ["-tt", "--", "100.70.0.2"])
  #expect(studio.shell(user: "-oBad") == nil)
  #expect(peers.last?.shell(user: "me") == nil)
}

@Test func tailnetConnectionState() throws {
  #expect(try Tailnet(data: Data(#"{"BackendState":"Running","Peer":null}"#.utf8)).peers.isEmpty)
  #expect(throws: FleetError.self) {
    try Tailnet(data: Data(#"{"BackendState":"Stopped"}"#.utf8))
  }
}

private func devices() throws -> [Tailnet.Peer] {
  try Tailnet(
    data: Data(
      """
      {"BackendState":"Running","Self":{"UserID":7},"User":{"8":{"DisplayName":"Sam","ProfilePicURL":"http://localhost/"}},"Peer":{
        "a":{"ID":"1","HostName":"atlas","UserID":7,"OS":"linux","TailscaleIPs":["100.70.0.1"]},
        "b":{"ID":"2","HostName":"mobile","UserID":8,"OS":"iOS","TailscaleIPs":["100.70.0.2"]},
        "c":{"ID":"3","HostName":"server","UserID":7,"Tags":["tag:lab"],"TailscaleIPs":["100.70.0.3"]},
        "d":{"ID":"4","HostName":"unknown","TailscaleIPs":["100.70.0.4"]}
      }}
      """.utf8)
  ).peers
}

@Test func ownershipIsAccountBasedUnlessTagged() throws {
  let peers = try devices()
  #expect(peers[0].ownership == .mine)
  #expect(peers[1].ownership == .person(.init(id: 8, name: "Sam", photo: nil)))
  #expect(peers[2].ownership == .tagged)
  #expect(peers[3].ownership == .unknown)
}

@Test func additionsPreserveFleetAndAvoidDuplicates() throws {
  let peer = try devices()[0]
  for source in [
    "version: 1", "version: 1\nmachines: {} # empty\n",
    "version: 1\nmachines: {old: {device: laptop}}\n",
    "version: 1\nmachines:\n    old: {} # keep\nbranch: custom\n",
    "version: 1\r\nmachines:\r\n  old: {}\r\n",
    "version: 1\r\nmachines:\n  a: {}\n  b: {}\nbranch: main\n",
    "version: 1\r\nmachines:\r\n  old: {}\r\nbranch: main",
  ] {
    let update = try peer.adding(to: source, hostname: "atlas")
    let fleet = try Fleet.parse(update)
    #expect(fleet.machines["atlas-2"]?.ssh == "100.70.0.1")
    #expect(try peer.adding(to: update, hostname: "atlas") == update)
    #expect(!source.contains("# keep") || update.contains("# keep"))
  }
  let existing = "version: 1\nmachines:\n  alias: {ssh: me@atlas}\n"
  #expect(try peer.adding(to: existing, hostname: "mac") == existing)
}

@Test func addingToDiskCreatesAStarterAndProtectsBrokenFiles() throws {
  let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  let file = folder.appendingPathComponent("fleet.yaml")
  let peers = try devices()
  try peers[1].add(to: file.path, hostname: "local")
  try peers[0].add(to: file.path, hostname: "local")
  let fleet = try Fleet.load(path: file.path)
  #expect(fleet.order == ["local", "mobile", "atlas"])
  #expect(fleet.machines["mobile"]?.ssh == nil)
  #expect(fleet.machines["mobile"]?.tailscale == "2")
  try "broken".write(to: file, atomically: true, encoding: .utf8)
  #expect(throws: (any Error).self) { try peers[2].add(to: file.path) }
  #expect(try String(contentsOf: file, encoding: .utf8) == "broken")
}

@Test func peerStatusChangesKeepGridOrderAndOwnerPhoto() throws {
  func peers(online: Bool) throws -> [Tailnet.Peer] {
    try Tailnet(
      data: Data(
        """
        {"BackendState":"Running","Self":{"UserID":1},
        "User":{"2":{"DisplayName":"Sam","ProfilePicURL":"https://lh3.googleusercontent.com/avatar"}},
        "Peer":{
          "b":{"ID":"b","UserID":2,"HostName":"lab","Online":true,"TailscaleIPs":["100.70.0.2"]},
          "a":{"ID":"a","UserID":2,"HostName":"lab","Online":\(online),"TailscaleIPs":["100.70.0.1"]}
        }}
        """.utf8)
    ).peers
  }
  let before = try peers(online: true)
  let after = try peers(online: false)
  #expect(before.map(\.id) == ["a", "b"])
  #expect(after.map(\.id) == before.map(\.id))
  #expect(
    after.first?.ownership
      == .person(
        .init(
          id: 2, name: "Sam",
          photo: URL(string: "https://lh3.googleusercontent.com/avatar"))))
}

/// Tailscale's app binary opens its window instead when it has none of a
/// shell's variables.
@Test func tailscaleIsAlwaysToldToBeACommandLine() throws {
  #expect(Tailnet.environment["TAILSCALE_BE_CLI"] == "1")
  #expect(Tailnet.environment["PATH"] == ProcessInfo.processInfo.environment["PATH"])
  if Tailnet.executable != nil {
    let command = try Tailnet.command(["status"], timeout: 5)
    #expect(command.environment?["TAILSCALE_BE_CLI"] == "1")
  }
}
@Test func anOldTailscaleIsToldApartFromItsUsage() {
  let usage = "flag provided but not defined: -proxy-protocol\nUSAGE\n  tailscale serve <target>"
  #expect(TemporaryServe.reason(usage).hasPrefix("Update Tailscale"))
  #expect(TemporaryServe.reason("Serve is not enabled.\n") == "Serve is not enabled.")
}
