import FleetKit
import Foundation
import NIOCore
import NIOSSH

/// One session channel running one command: once the machine accepts the
/// command, standard input is sent and closed; output is passed on as it
/// comes, and the exit status ends it.
final class ExecHandler: ChannelInboundHandler {
  typealias InboundIn = SSHChannelData
  typealias OutboundOut = SSHChannelData
  private let command: String
  private let input: Data
  private let streams: SSHClient.Streams
  private let exit: EventLoopPromise<Int32>
  private var status: Int32?
  init(command: String, input: Data, streams: SSHClient.Streams, exit: EventLoopPromise<Int32>) {
    self.command = command
    self.input = input
    self.streams = streams
    self.exit = exit
  }
  func handlerAdded(context: ChannelHandlerContext) {
    // The command's end of output arrives before its exit status.
    try? context.channel.syncOptions?.setOption(ChannelOptions.allowRemoteHalfClosure, value: true)
  }
  func channelActive(context: ChannelHandlerContext) {
    context.triggerUserOutboundEvent(
      SSHChannelRequestEvent.ExecRequest(command: command, wantReply: true), promise: nil)
    context.fireChannelActive()
  }
  func userInboundEventTriggered(context: ChannelHandlerContext, event: Any) {
    switch event {
    case is ChannelSuccessEvent:
      if !input.isEmpty {
        let data = SSHChannelData(
          type: .channel, data: .byteBuffer(context.channel.allocator.buffer(bytes: input)))
        context.write(wrapOutboundOut(data), promise: nil)
      }
      context.flush()
      context.close(mode: .output, promise: nil)
    case is ChannelFailureEvent:
      exit.fail(FleetError("The machine refused to run the command"))
      context.close(promise: nil)
    case let event as SSHChannelRequestEvent.ExitStatus:
      status = Int32(truncatingIfNeeded: event.exitStatus)
    case is SSHChannelRequestEvent.ExitSignal:
      status = 255
    default:
      context.fireUserInboundEventTriggered(event)
    }
  }
  func channelRead(context: ChannelHandlerContext, data: NIOAny) {
    let message = unwrapInboundIn(data)
    guard case .byteBuffer(let buffer) = message.data else { return }
    let bytes = Data(buffer.readableBytesView)
    switch message.type {
    case .channel: streams.output(bytes)
    case .stdErr: streams.errorOutput(bytes)
    default: break
    }
  }
  func channelInactive(context: ChannelHandlerContext) {
    if let status { exit.succeed(status) } else { exit.fail(SSHError.connectionLost) }
    context.fireChannelInactive()
  }
}
