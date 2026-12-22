import Foundation
import Network

/// A TCP connection that carries messages, each after its length in four bytes.
package final class FrameConnection: Sendable {
  private let connection: NWConnection
  package init(_ connection: NWConnection) { self.connection = connection }
  /// Connects within `timeout`, then does `work`; the connection ends with it.
  package func use<T: Sendable>(
    timeout: Duration, _ work: @escaping @Sendable (FrameConnection) async throws -> T
  ) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
      group.addTask {
        try await self.open()
        return try await work(self)
      }
      group.addTask {
        try await Task.sleep(for: timeout)
        throw FleetError("No answer")
      }
      defer {
        group.cancelAll()
        connection.cancel()
      }
      do { return try await group.next()! } catch {
        // Ends whatever still waits on the connection, or the group would too.
        connection.cancel()
        throw error
      }
    }
  }
  private func open() async throws {
    let states = AsyncStream<NWConnection.State> { continuation in
      connection.stateUpdateHandler = { continuation.yield($0) }
    }
    connection.start(queue: .global(qos: .userInitiated))
    for await state in states {
      switch state {
      case .ready: return
      case .failed(let error), .waiting(let error): throw error
      case .cancelled: throw CancellationError()
      default: break
      }
    }
    throw CancellationError()
  }
  package func receive(count: Int) async throws -> Data {
    guard count > 0 else { return Data() }
    return try await withCheckedThrowingContinuation { continuation in
      connection.receive(minimumIncompleteLength: count, maximumLength: count) {
        data, _, _, error in
        if let data, data.count == count {
          continuation.resume(returning: data)
        } else {
          continuation.resume(throwing: error ?? FleetError("The connection ended early"))
        }
      }
    }
  }
  package func receive(limit: Int) async throws -> Data {
    let length = try await receive(count: 4).reduce(0) { $0 << 8 | Int($1) }
    guard length <= limit else { throw FleetError("The message is too long") }
    return try await receive(count: length)
  }
  package func send(_ data: Data) async throws {
    let length = withUnsafeBytes(of: UInt32(data.count).bigEndian) { Data($0) }
    try await withCheckedThrowingContinuation {
      (continuation: CheckedContinuation<Void, any Error>) in
      connection.send(
        content: length + data,
        completion: .contentProcessed { error in
          if let error { continuation.resume(throwing: error) } else { continuation.resume() }
        })
    }
  }
}
