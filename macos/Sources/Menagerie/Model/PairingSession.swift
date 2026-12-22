import Foundation
import MenagerieCore
import Observation

/// One showing of the pairing code: this Mac answers for as long as it lasts.
@MainActor @Observable final class PairingSession {
  enum State: Equatable {
    case starting
    case showing(PairingInvitation)
    case paired(String)
    case expired
    case failed(String)
  }
  static let lifetime: Duration = .seconds(300)
  private(set) var state = State.starting
  /// Why the last phone that scanned the code was turned away.
  private(set) var refusal: String?
  private let offer: PairingOffer
  init(offer: PairingOffer) { self.offer = offer }

  /// Shows a code until a phone pairs, it expires or the task is cancelled.
  func run() async {
    state = .starting
    refusal = nil
    do {
      let tailnet = try await Task.detached { try Tailnet.read() }.value
      guard let me = tailnet.me else { throw FleetError("Tailscale did not name this Mac.") }
      let key = Sealed.newKey()
      let host = try PairingHost(key: key) { [heard = Hearing(self), offer] address in
        await Self.answer(address, offer: offer) { await heard.session?.heard($0) }
      }
      defer { host.stop() }
      let port = try await host.start()
      let serve = try TemporaryServe(port: port) { [weak self] said in
        Task { @MainActor in self?.serveEnded(said) }
      }
      defer { serve.stop() }
      state = .showing(.init(mac: me.name, address: me.address, port: port, key: key))
      // The phone that paired can still ask again while the sheet stays open.
      try? await Task.sleep(for: Self.lifetime)
      if case .showing = state { state = .expired }
    } catch {
      state = .failed((error as? FleetError)?.description ?? error.localizedDescription)
    }
  }

  private nonisolated static func answer(
    _ address: String, offer: PairingOffer,
    heard: @Sendable (Result<String, FleetError>) async -> Void
  ) async -> PairingAnswer {
    do {
      // Read again: the phone may have joined the tailnet since.
      let accepted = try await Task.detached {
        try offer.accept(address, tailnet: Tailnet.read())
      }.value
      await heard(.success(accepted.phone.name))
      return accepted.answer
    } catch {
      let problem = error as? FleetError ?? FleetError(error.localizedDescription)
      await heard(.failure(problem))
      return .refused(problem.description)
    }
  }
  private func heard(_ outcome: Result<String, FleetError>) {
    guard case .showing = state else { return }
    switch outcome {
    case .success(let name): state = .paired(name)
    case .failure(let problem): refusal = problem.description
    }
  }
  private func serveEnded(_ said: String) {
    guard case .showing = state else { return }
    state = .failed(said.isEmpty ? "Tailscale stopped sharing the pairing code." : said)
  }
}

/// The session as another task holds it, without keeping it alive.
@MainActor private final class Hearing {
  weak var session: PairingSession?
  init(_ session: PairingSession) { self.session = session }
}
