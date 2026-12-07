import Foundation
import NIOCore
import NIOSSH

/// Watches the connection: auth banners and the moment it is let in go to the
/// caller, and an error, such as a refused host key or sign-in, ends the
/// command with that error.
final class ConnectionEvents: ChannelInboundHandler {
  typealias InboundIn = Any
  private let streams: SSHClient.Streams
  private let exit: EventLoopPromise<Int32>
  init(streams: SSHClient.Streams, exit: EventLoopPromise<Int32>) {
    self.streams = streams
    self.exit = exit
  }
  func userInboundEventTriggered(context: ChannelHandlerContext, event: Any) {
    switch event {
    case let event as NIOUserAuthBannerEvent: streams.banner(event.message)
    case is UserAuthSuccessEvent: streams.authenticated()
    default: break
    }
    context.fireUserInboundEventTriggered(event)
  }
  func errorCaught(context: ChannelHandlerContext, error: any Error) {
    exit.fail(error)
    context.close(promise: nil)
  }
}
