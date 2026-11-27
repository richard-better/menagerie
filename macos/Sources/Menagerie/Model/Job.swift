import MenagerieCore
import Observation

@MainActor @Observable final class Job {
  var text = ""
  var running = true
  var result: String?
  let cancel = Cancellation()
  let output = OutputBuffer()
  func append(_ chunk: String) { output.append(chunk) }
}
