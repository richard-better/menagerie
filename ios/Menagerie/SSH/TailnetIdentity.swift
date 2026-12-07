import FleetKit
import NIOCore
import NIOSSH

/// Offers no key or password: Tailscale SSH knows the phone by its tailnet
/// identity. A machine that asks for more is not running Tailscale SSH, or its
/// policy does not let this device in as this user.
final class TailnetIdentity: NIOSSHClientUserAuthenticationDelegate {
  private let destination: SSHDestination
  private var offered = false
  init(destination: SSHDestination) { self.destination = destination }
  func nextAuthenticationType(
    availableMethods: NIOSSHAvailableUserAuthenticationMethods,
    nextChallengePromise: EventLoopPromise<NIOSSHUserAuthenticationOffer?>
  ) {
    guard !offered else {
      nextChallengePromise.fail(
        FleetError(
          "\(destination.host) did not let \(destination.user) in without a key. Turn on Tailscale "
            + "SSH there, and allow this device in the tailnet's SSH policy."))
      return
    }
    offered = true
    nextChallengePromise.succeed(
      NIOSSHUserAuthenticationOffer(
        username: destination.user, serviceName: "ssh-connection", offer: .none))
  }
}
