import Foundation
import MenagerieCore
import Observation

@MainActor @Observable final class Job {
  var text = ""
  var running = true
  var result: String?
  /// Where to sign in when Tailscale held the connection for a check.
  var signIn: URL?
  let cancel = Cancellation()
  let output = OutputBuffer()
  func append(_ chunk: String) { output.append(chunk) }
}
