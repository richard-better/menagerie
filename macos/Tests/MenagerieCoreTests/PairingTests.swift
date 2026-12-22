import Foundation
import Network
import Testing

@testable import FleetKit
@testable import MenagerieCore

private let key = [UInt8](0..<32)

@Test func aCodeReadsBackAndPointsOnlyAtTheTailnet() throws {
  let code = PairingInvitation(mac: "Anna’s Mac & co", address: "100.64.0.1", port: 4000, key: key)
  #expect(PairingInvitation(code.url) == code)
  for address in ["192.168.1.4", "example.com", "100.128.0.1", "::1"] {
    let other = PairingInvitation(mac: "mac", address: address, port: 4000, key: key)
    #expect(PairingInvitation(other.url) == nil, "\(address)")
  }
  #expect(PairingInvitation(URL(string: "menagerie://machine/studio")!) == nil)
  let short = PairingInvitation(mac: "mac", address: "100.64.0.1", port: 4000, key: [1, 2])
  #expect(PairingInvitation(short.url) == nil)
}

/// Calls `port` as Tailscale would for the phone at `address`.
private func call(
  _ port: UInt16, from address: String, key: [UInt8]
) async throws -> PairingAnswer {
  let connection = NWConnection(
    host: "127.0.0.1", port: .init(rawValue: port)!, using: .tcp)
  let proxy = Data("PROXY TCP4 \(address) 100.64.0.1 5000 \(port)\r\n".utf8)
  let request = try Sealed.seal(
    JSONEncoder().encode(PairingRequest()), key: key, purpose: PairingInvitation.requestPurpose)
  let answer = try await FrameConnection(connection).use(timeout: .seconds(5)) {
    connection.send(content: proxy, completion: .idempotent)
    try await $0.send(request)
    return try await $0.receive(limit: 1 << 20)
  }
  return try JSONDecoder().decode(
    PairingAnswer.self,
    from: Sealed.open(answer, key: key, purpose: PairingInvitation.answerPurpose))
}

@Test func aCodeWorksForOnePhoneThatHasSeenIt() async throws {
  let host = try PairingHost(key: key) { address in
    address == "100.64.0.9"
      ? .refused("another account")
      : .paired(
        Pairing(mac: "mac", host: "mac", agentPort: 1, id: address, key: []), fleet: "",
        hostKeys: [:])
  }
  let port = try await host.start()
  defer { host.stop() }
  await #expect(throws: (any Error).self) {
    try await call(port, from: "100.64.0.2", key: [UInt8](repeating: 0, count: 32))
  }
  // A refusal does not use the code up.
  #expect(try await call(port, from: "100.64.0.9", key: key) == .refused("another account"))
  let first = try await call(port, from: "100.64.0.2", key: key)
  guard case .paired(let pairing, _, _) = first else {
    Issue.record("not paired")
    return
  }
  #expect(pairing.id == "100.64.0.2")
  #expect(try await call(port, from: "100.64.0.2", key: key) == first, "a lost answer")
  guard case .refused = try await call(port, from: "100.64.0.3", key: key) else {
    Issue.record("a second phone was let in")
    return
  }
}

private struct Desk {
  let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
  let offer: PairingOffer
  let tailnet: Tailnet
  init() throws {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let fleet = folder.appending(path: "fleet.yaml").path
    try """
    version: 1
    machines:
      studio: { agent: "http://localhost:9200", services: [{ name: Web, url: "http://127.0.0.1:80" }] }
      home: { agent: "http://home:9184", ssh: box }
    """.write(toFile: fleet, atomically: true, encoding: .utf8)
    offer = PairingOffer(
      fleetPath: fleet, phones: PairedPhones(path: folder.path + "/state/phones.json"))
    tailnet = try Tailnet(
      data: Data(
        """
        {"BackendState":"Running",
         "Self":{"UserID":7,"HostName":"studio","DNSName":"mac.t.ts.net.","TailscaleIPs":["100.64.0.1"]},
         "Peer":{
          "a":{"ID":"1","HostName":"iphone","UserID":7,"OS":"iOS","TailscaleIPs":["100.64.0.2"]},
          "b":{"ID":"2","HostName":"theirs","UserID":8,"OS":"iOS","TailscaleIPs":["100.64.0.3"]},
          "c":{"ID":"3","DNSName":"home.t.ts.net.","UserID":7,"TailscaleIPs":["100.64.0.4"],
            "sshHostKeys":["ssh-ed25519 AAAA"]}}}
        """.utf8))
  }
}

@Test func aPairedPhoneGetsTheFleetAsItCanReachIt() throws {
  let desk = try Desk()
  defer { try? FileManager.default.removeItem(at: desk.folder) }
  let (phone, answer) = try desk.offer.accept("100.64.0.2", tailnet: desk.tailnet) { _ in "me@home"
  }
  guard case .paired(let pairing, let text, let hostKeys) = answer else {
    Issue.record("not paired")
    return
  }
  #expect(pairing.host == "mac.t.ts.net" && pairing.agentPort == 9200)
  #expect(hostKeys == ["home": ["ssh-ed25519 AAAA"]])
  let fleet = try Fleet.parse(text).forPhone(pairing)
  #expect(fleet.machines["studio"]?.agent == "http://mac.t.ts.net:9200")
  #expect(fleet.machines["studio"]?.services.first?.url == "http://mac.t.ts.net:80")
  #expect(fleet.machines["home"]?.ssh == "me@home")
  #expect(fleet.machines["home"]?.agent == "http://home:9184")

  let phones = desk.offer.phones
  #expect(try phones.list(fleet: desk.offer.fleetPath).map(\.id) == [phone.id])
  #expect(try phones.list(fleet: "/other").isEmpty)
  let mode = try FileManager.default.attributesOfItem(atPath: phones.path)[.posixPermissions]
  #expect(mode as? Int == 0o600)
  // Pairing again replaces the phone, and its old key with it.
  let again = try desk.offer.accept("100.64.0.2", tailnet: desk.tailnet) { _ in nil }.phone
  #expect(again.id != phone.id)
  #expect(try phones.list(fleet: desk.offer.fleetPath).map(\.id) == [again.id])
  try phones.remove(again.id)
  #expect(try phones.list(fleet: desk.offer.fleetPath).isEmpty)
}

@Test func anotherAccountsPhoneIsNotPaired() throws {
  let desk = try Desk()
  defer { try? FileManager.default.removeItem(at: desk.folder) }
  for address in ["100.64.0.3", "100.64.0.99"] {
    #expect(throws: FleetError.self) {
      try desk.offer.accept(address, tailnet: desk.tailnet) { _ in nil }
    }
  }
  #expect(try desk.offer.phones.list(fleet: desk.offer.fleetPath).isEmpty)
}

@Test func anSSHConfigurationIsWrittenOutForThePhone() {
  #expect(PairingOffer.login(from: "host box\nuser me\nhostname home\nport 22\n") == "me@home")
  #expect(
    PairingOffer.login(from: "user me\nhostname home\nport 2222\n") == "ssh://me@home:2222")
  #expect(PairingOffer.login(from: "user me\n") == nil)
}
