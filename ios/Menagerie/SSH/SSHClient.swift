import FleetKit
import Foundation
import NIOCore
import NIOSSH
import NIOTransportServices

/// Runs one command on another machine over SSH, as `ssh user@host command`
/// would: no terminal, standard input sent and closed, output streamed back.
///
/// It offers no key: Tailscale SSH lets the phone in by its tailnet identity.
/// In check mode Tailscale first sends a sign-in link as an auth banner and
/// holds the connection until the sign-in is approved; `banner` hears it.
enum SSHClient {
  struct Streams: Sendable {
    /// An auth banner, sent before the connection is let in.
    var banner: @Sendable (String) -> Void = { _ in }
    /// The machine let the connection in.
    var authenticated: @Sendable () -> Void = {}
    var output: @Sendable (Data) -> Void = { _ in }
    var errorOutput: @Sendable (Data) -> Void = { _ in }
  }
  /// Runs `command` and returns its exit status. Cancelling the task closes the
  /// connection; whatever the command started on its own carries on.
  static func run(
    _ command: String, on destination: SSHDestination, input: Data = Data(),
    streams: Streams = Streams()
  ) async throws -> Int32 {
    let loop = NIOTSEventLoopGroup.singleton.next()
    let exit = loop.makePromise(of: Int32.self)
    let bootstrap = NIOTSConnectionBootstrap(group: loop)
      .connectTimeout(.seconds(10))
      .channelInitializer { channel in
        channel.eventLoop.makeCompletedFuture {
          let ssh = NIOSSHHandler(
            role: .client(
              .init(
                userAuthDelegate: TailnetIdentity(destination: destination),
                serverAuthDelegate: PinnedHostKey(destination: destination))),
            allocator: channel.allocator, inboundChildChannelInitializer: nil)
          let sync = channel.pipeline.syncOperations
          try sync.addHandler(ssh)
          try sync.addHandler(ConnectionEvents(streams: streams, exit: exit))
          // Opened once the connection is let in, however long that takes.
          ssh.createChannel(nil, channelType: .session) { child, _ in
            child.eventLoop.makeCompletedFuture {
              try child.pipeline.syncOperations.addHandler(
                ExecHandler(command: command, input: input, streams: streams, exit: exit))
            }
          }
        }
      }
    let connecting = Task {
      try await bootstrap.connect(host: destination.host, port: destination.port).get()
    }
    return try await withTaskCancellationHandler {
      let channel: any Channel
      do {
        channel = try await connecting.value
      } catch {
        throw FleetError("Could not reach \(destination.host): \(error.localizedDescription)")
      }
      channel.closeFuture.whenComplete { _ in exit.fail(SSHError.connectionLost) }
      defer { channel.close(promise: nil) }
      return try await exit.futureResult.get()
    } onCancel: {
      connecting.cancel()
      exit.fail(CancellationError())
      Task { try? await connecting.value.close() }
    }
  }
}

enum SSHError: Error, CustomStringConvertible {
  case connectionLost
  var description: String {
    switch self {
    case .connectionLost: "The connection ended before the command did"
    }
  }
}
