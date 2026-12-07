import NIOCore
import NIOSSH

/// Trusts the host key a machine showed the first time, and only that one.
final class PinnedHostKey: NIOSSHClientServerAuthenticationDelegate {
  private let destination: SSHDestination
  init(destination: SSHDestination) { self.destination = destination }
  func validateHostKey(hostKey: NIOSSHPublicKey, validationCompletePromise: EventLoopPromise<Void>)
  {
    do {
      try HostKeys.check(
        String(openSSHPublicKey: hostKey), for: destination.host, port: destination.port)
      validationCompletePromise.succeed(())
    } catch {
      validationCompletePromise.fail(error)
    }
  }
}
