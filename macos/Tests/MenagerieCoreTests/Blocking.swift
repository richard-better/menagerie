import Foundation

/// Runs blocking work, such as waiting for a process, on a thread of its own.
/// On the tasks' shared threads, a few such waits at once would starve every
/// other test of them until a process ended: a runner with three cores has
/// only three.
func blocking<T: Sendable>(_ work: @escaping @Sendable () throws -> T) -> Task<T, any Error> {
  Task {
    try await withCheckedThrowingContinuation { continuation in
      Thread.detachNewThread { continuation.resume(with: Result { try work() }) }
    }
  }
}
