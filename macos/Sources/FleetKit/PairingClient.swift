import CryptoKit
import Foundation
import Network

/// The iPhone's side of pairing.
public enum PairingClient {
  /// Calls the Mac that showed `invitation`. Safe to ask again: until its code
  /// goes away, the Mac gives the same phone the same answer.
  public static func pair(_ invitation: PairingInvitation) async throws -> PairingAnswer {
    // The code can be scanned a moment before Tailscale serves it.
    var attempts = 3
    while true {
      attempts -= 1
      do {
        return try await ask(invitation)
      } catch is CryptoKitError {
        throw FleetError("That is not the Mac that showed this code.")
      } catch {
        try Task.checkCancellation()
        guard attempts > 0 else {
          throw FleetError(
            "Could not reach \(invitation.mac). Check that Tailscale is connected on this iPhone "
              + "and that the Mac still shows the code.")
        }
        try await Task.sleep(for: .seconds(1))
      }
    }
  }
  private static func ask(_ invitation: PairingInvitation) async throws -> PairingAnswer {
    guard let port = NWEndpoint.Port(rawValue: invitation.port) else {
      throw FleetError("Invalid port")
    }
    let connection = FrameConnection(
      NWConnection(host: .init(invitation.address), port: port, using: .tcp))
    let request = try Sealed.seal(
      JSONEncoder().encode(PairingRequest()), key: invitation.key,
      purpose: PairingInvitation.requestPurpose)
    let answer = try await connection.use(timeout: .seconds(10)) {
      try await $0.send(request)
      return try await $0.receive(limit: 4 * 1024 * 1024)
    }
    return try JSONDecoder().decode(
      PairingAnswer.self,
      from: Sealed.open(answer, key: invitation.key, purpose: PairingInvitation.answerPurpose))
  }
}
