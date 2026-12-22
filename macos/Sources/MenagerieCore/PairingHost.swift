import FleetKit
import Foundation
import Network
import Synchronization

/// The Mac's side of pairing: listens on loopback, behind a `TemporaryServe`,
/// for the phone that scanned its code. One phone gets an answer; the same
/// phone may ask again, in case the first answer was lost on the way.
public final class PairingHost: Sendable {
  /// Answers a phone calling from a tailnet address.
  public typealias Answer = @Sendable (_ address: String) async -> PairingAnswer
  private let key: [UInt8]
  private let answer: Answer
  private let listener: NWListener
  private let turn = Turn()

  public init(key: [UInt8], answer: @escaping Answer) throws {
    self.key = key
    self.answer = answer
    let parameters = NWParameters.tcp
    parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
    listener = try NWListener(using: parameters)
    listener.newConnectionLimit = 32
  }
  /// Starts listening and returns the port.
  public func start() async throws -> UInt16 {
    let states = AsyncStream<NWListener.State> { continuation in
      listener.stateUpdateHandler = { continuation.yield($0) }
    }
    listener.newConnectionHandler = { [self] connection in
      Task { try? await serve(connection) }
    }
    listener.start(queue: .global(qos: .userInitiated))
    for await state in states {
      switch state {
      case .ready:
        guard let port = listener.port?.rawValue else { throw FleetError("No port to listen on") }
        return port
      case .failed(let error), .waiting(let error): throw error
      case .cancelled: throw CancellationError()
      default: break
      }
    }
    throw CancellationError()
  }
  public func stop() { listener.cancel() }

  private func serve(_ connection: NWConnection) async throws {
    try await FrameConnection(connection).use(timeout: .seconds(20)) { [self] connection in
      let caller = try await Self.caller(connection)
      // Whoever cannot seal a request has not seen the code, and hears nothing.
      let request = try JSONDecoder().decode(
        PairingRequest.self,
        from: Sealed.open(
          try await connection.receive(limit: 4096), key: key,
          purpose: PairingInvitation.requestPurpose))
      let reply =
        request.version == 1
        ? await turn.reply(to: caller, answer)
        : .refused("Update Menagerie on this Mac to pair with this iPhone.")
      try await connection.send(
        Sealed.seal(
          JSONEncoder().encode(reply), key: key, purpose: PairingInvitation.answerPurpose))
    }
  }
  /// The address in the line Tailscale puts first:
  /// `PROXY TCP4 <from> <to> <port> <port>`.
  private static func caller(_ connection: FrameConnection) async throws -> String {
    var line = Data()
    while line.last != UInt8(ascii: "\n") {
      guard line.count < 107 else { throw FleetError("Not a PROXY line") }
      line += try await connection.receive(count: 1)
    }
    let words = String(decoding: line, as: UTF8.self).split(whereSeparator: \.isWhitespace)
    guard words.count == 6, words[0] == "PROXY", TailscaleAddress.isValid(String(words[2])) else {
      throw FleetError("Not a PROXY line")
    }
    return String(words[2])
  }
}

/// Whose turn it is: the first phone paired keeps it. One call at a time.
private actor Turn {
  private var paired: (address: String, answer: PairingAnswer)?
  private var last: Task<PairingAnswer, Never>?
  func reply(to address: String, _ answer: @escaping PairingHost.Answer) async -> PairingAnswer {
    let before = last
    let task = Task {
      _ = await before?.value
      return await self.decide(address, answer)
    }
    last = task
    return await task.value
  }
  private func decide(_ address: String, _ answer: PairingHost.Answer) async -> PairingAnswer {
    if let paired {
      return paired.address == address
        ? paired.answer
        : .refused("This code was used by another iPhone. Show a new one on the Mac.")
    }
    let reply = await answer(address)
    if case .paired = reply { paired = (address, reply) }
    return reply
  }
}
