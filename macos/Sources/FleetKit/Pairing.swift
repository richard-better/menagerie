import Foundation

/// What an iPhone keeps from pairing with a Mac: where that Mac is, and what
/// it needs to follow the Mac's fleet file.
public struct Pairing: Codable, Equatable, Sendable {
  /// The Mac's name, to show.
  public var mac: String
  /// Where the Mac answers on the tailnet: its MagicDNS name, or its address.
  public var host: String
  /// The port of the Mac's agent, which hands out later versions of the file.
  public var agentPort: Int
  /// This phone, as the Mac's agent knows it, and the key they share.
  public var id: String
  public var key: [UInt8]
  /// What the Mac's SSH configuration makes of an `ssh:` the phone could not
  /// follow by itself, such as an alias.
  public var logins: [String: String]
  public init(
    mac: String, host: String, agentPort: Int, id: String, key: [UInt8],
    logins: [String: String] = [:]
  ) {
    self.mac = mac
    self.host = host
    self.agentPort = agentPort
    self.id = id
    self.key = key
    self.logins = logins
  }

  /// The purpose an agent seals its answer for: one phone's one request.
  static func copyPurpose(of what: String = "fleet", id: String, nonce: String) -> String {
    "menagerie \(what) \(id) \(nonce)"
  }
  /// The Mac's fleet file as it is now, from its agent.
  public func fetchFleet(session: URLSession = .shared) async throws -> String {
    String(decoding: try await fetch("fleet", session: session), as: UTF8.self)
  }
  /// The choices turned on on the Mac, as its agent lists them (`choices(in:)`).
  public func fetchPlugins(session: URLSession = .shared) async throws -> Data {
    try await fetch("plugins", session: session)
  }
  public static func choices(in list: Data) throws -> [ChoicePlugin] {
    try JSONDecoder().decode([LocalPlugin].self, from: list).compactMap(\.choicePlugin)
  }
  private func fetch(_ what: String, session: URLSession) async throws -> Data {
    let nonce = Sealed.newKey().map { String(format: "%02x", $0) }.joined()
    let (data, _) = try await Poller.get(
      "http://\(host):\(agentPort)/\(what)/\(id)?nonce=\(nonce)", session: session)
    return try Sealed.open(
      data, key: key, purpose: Self.copyPurpose(of: what, id: id, nonce: nonce))
  }
}

/// What the phone tells the Mac when it scans the code.
public struct PairingRequest: Codable, Equatable, Sendable {
  public var version = 1
  public init() {}
}

/// What the Mac answers.
public enum PairingAnswer: Codable, Equatable, Sendable {
  case paired(Pairing, fleet: String, hostKeys: [String: [String]])
  case refused(String)
}

/// What the Mac's QR code says: where to call it, and a key that proves whoever
/// calls has seen the code. The key itself is never sent: it seals the request
/// and the answer, so nothing between the two devices can stand in for either.
public struct PairingInvitation: Hashable, Sendable {
  public var mac: String
  public var address: String
  public var port: UInt16
  public var key: [UInt8]
  public static let requestPurpose = "menagerie pairing request"
  public static let answerPurpose = "menagerie pairing answer"

  public init(mac: String, address: String, port: UInt16, key: [UInt8]) {
    self.mac = mac
    self.address = address
    self.port = port
    self.key = key
  }
  public var url: URL {
    var parts = URLComponents()
    parts.scheme = "menagerie"
    parts.host = "pair"
    parts.queryItems = [
      .init(name: "v", value: "1"), .init(name: "mac", value: mac),
      .init(name: "at", value: address), .init(name: "port", value: String(port)),
      .init(name: "key", value: key.map { String(format: "%02x", $0) }.joined()),
    ]
    return parts.url!
  }
  /// Reads a code. A link can come from anywhere, so it may only point at a
  /// device on the tailnet.
  public init?(_ url: URL) {
    guard url.scheme == "menagerie", url.host() == "pair",
      let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
    else { return nil }
    let values = Dictionary(
      items.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { a, _ in a })
    guard values["v"] == "1", let mac = values["mac"], !mac.isEmpty, mac.count <= 100,
      let address = values["at"], TailscaleAddress.isValid(address),
      let port = values["port"].flatMap(UInt16.init), port > 0,
      let hex = values["key"], hex.count == 64, hex.allSatisfy(\.isHexDigit)
    else { return nil }
    let digits = Array(hex)
    let key = stride(from: 0, to: 64, by: 2).compactMap {
      UInt8(String(digits[$0...$0 + 1]), radix: 16)
    }
    guard key.count == 32 else { return nil }
    self.init(mac: mac, address: address, port: port, key: key)
  }
}
