import Foundation
import MenagerieCore
import Observation

@MainActor @Observable final class Job {
  var text = ""
  var running = true
  var result: String?
  /// Where to sign in while Tailscale holds the connection for a check.
  var signIn: URL?
  /// The rebuild on another machine this job follows. It runs there on its
  /// own, so it carries on if the app quits and is followed again afterwards.
  var remote: RemoteJob?
  let action: Deployment.Action
  let cancel = Cancellation()
  init(action: Deployment.Action = .sync) { self.action = action }
  let output = OutputBuffer()
  func append(_ chunk: String) { output.append(chunk) }
}
