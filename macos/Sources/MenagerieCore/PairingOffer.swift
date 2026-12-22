import FleetKit
import Foundation

/// What this Mac gives a phone that pairs with it.
public struct PairingOffer: Sendable {
  public var fleetPath: String
  public var phones: PairedPhones
  public init(fleetPath: String, phones: PairedPhones = PairedPhones()) {
    self.fleetPath = fleetPath
    self.phones = phones
  }

  /// Pairs the phone at `address`, or says why not.
  public func accept(
    _ address: String, tailnet: Tailnet, login: (String) -> String? = Self.resolve
  ) throws -> (phone: PairedPhone, answer: PairingAnswer) {
    guard let me = tailnet.me else { throw FleetError("Tailscale did not name this Mac.") }
    guard let peer = tailnet.peer(at: address), peer.ownership == .mine else {
      throw FleetError(
        "This iPhone is signed in to Tailscale with another account. Use the same account on both.")
    }
    let text = try String(contentsOfFile: fleetPath, encoding: .utf8)
    let fleet = try Fleet.parse(text)
    var logins: [String: String] = [:]
    var hostKeys: [String: [String]] = [:]
    for (name, machine) in fleet.machines {
      guard let ssh = machine.ssh else { continue }
      if let login = login(ssh), login != ssh { logins[ssh] = login }
      if let peer = tailnet.peers.first(where: { $0.configuredName(in: fleet) == name }),
        !peer.sshHostKeys.isEmpty, let host = Self.host(logins[ssh] ?? ssh)
      {
        hostKeys[host] = peer.sshHostKeys
      }
    }
    let local = fleet.machines.first { Deployment.isLocal($0.key, $0.value) }?.value
    let port = local?.agent.flatMap(URLComponents.init(string:))?.port ?? 9184
    let phone = PairedPhone(name: peer.name, device: peer.id, fleet: fleetPath)
    try phones.add(phone)
    let pairing = Pairing(
      mac: me.name, host: me.dns.isEmpty ? me.address : me.dns, agentPort: port, id: phone.id,
      key: phone.key, logins: logins)
    return (phone, .paired(pairing, fleet: text, hostKeys: hostKeys))
  }

  private static func host(_ ssh: String) -> String? {
    if ssh.hasPrefix("ssh://") { return URLComponents(string: ssh)?.host }
    return ssh.split(separator: "@").last.map(String.init)
  }
  /// Where this Mac's SSH configuration takes `ssh:`, written so that a phone
  /// with none gets there too.
  public static func resolve(_ ssh: String) -> String? {
    guard let result = try? Runner.run(Command("/usr/bin/ssh", ["-G", "--", ssh], timeout: 5)),
      result.status == 0
    else { return nil }
    return login(from: result.output)
  }
  static func login(from configuration: String) -> String? {
    var values: [Substring: Substring] = [:]
    for line in configuration.split(separator: "\n") {
      let words = line.split(separator: " ", maxSplits: 1)
      if words.count == 2, values[words[0]] == nil { values[words[0]] = words[1] }
    }
    guard let user = values["user"], let host = values["hostname"], let port = values["port"] else {
      return nil
    }
    return port == "22" ? "\(user)@\(host)" : "ssh://\(user)@\(host):\(port)"
  }
}
