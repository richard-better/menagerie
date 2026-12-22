import Foundation
import MenagerieCore
import Observation

@MainActor @Observable final class Job {
  var text = ""
  /// Where the job's time has gone so far.
  var trace = Trace()
  var running = true
  var result: String?
  /// When it ended, however it went.
  var ended: Date?
  /// Where to sign in while Tailscale holds the connection for a check.
  var signIn: URL?
  /// The rebuild on another machine this job follows. It runs there on its
  /// own, so it carries on if the app quits and is followed again afterwards.
  var remote: RemoteJob?
  let action: Deployment.Action
  /// The generation the machine ran as the job started, to tell whether it
  /// made a new one.
  var generationBefore: UInt64?
  let cancel = Cancellation()
  init(action: Deployment.Action = .sync) { self.action = action }
  let output = OutputBuffer()
  func append(_ chunk: String) { output.append(chunk) }
}
