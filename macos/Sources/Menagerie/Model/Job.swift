import Foundation
import MenagerieCore
import Observation

@MainActor @Observable final class Job {
  var text = ""
  var running = true
  var result: String?
  /// Where to sign in when Tailscale held the connection for a check.
  var signIn: URL?
  let action: Deployment.Action
  let cancel = Cancellation()
  init(action: Deployment.Action = .sync) { self.action = action }
  let output = OutputBuffer()
  func append(_ chunk: String) { output.append(chunk) }
}
