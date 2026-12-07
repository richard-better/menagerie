import Foundation
import Synchronization
import Testing

@testable import MenagerieCore

private let prompt = """
  # Tailscale SSH requires an additional check.
  # To authenticate, visit: https://login.tailscale.com/a/abc123
  """
private let link = "https://login.tailscale.com/a/abc123"

/// What a watch reported, in order.
private final class Reports: Sendable {
  private let urls = Mutex([URL?]())
  var all: [String?] { urls.withLock { $0.map { $0?.absoluteString } } }
  func record(_ url: URL?) { urls.withLock { $0.append(url) } }
}

@Test func theBannerIsReadWholeAcrossChunks() {
  let reports = Reports()
  let watch = SignInWatch(report: reports.record)
  let text = prompt + "\r\n"
  let split = text.index(text.endIndex, offsetBy: -6)
  watch.standardError(Data(text[..<split].utf8))
  #expect(watch.url == nil)
  watch.standardError(Data(text[split...].utf8))
  #expect(reports.all == [link])
}
@Test(arguments: [
  "# Tailscale SSH requires an additional check.\n# To authenticate, visit: https://example.com/a/x\n",
  "# Tailscale SSH requires an additional check.\n# To authenticate, visit: https://login.tailscale.com.evil.example/a/x\n",
  "# Tailscale SSH requires an additional check.\n# To authenticate, visit: https://x@login.tailscale.com/a/x\n",
  "build: # Tailscale SSH requires an additional check.\nlog: # To authenticate, visit: https://login.tailscale.com/a/x\n",
  "# To authenticate, visit: https://login.tailscale.com/a/x\n",
  // Output after the prompt: the connection already went on.
  "# Tailscale SSH requires an additional check.\n# To authenticate, visit: https://login.tailscale.com/a/x\nbuilding\n",
])
func anythingButTailscalesOwnPromptIsIgnored(output: String) {
  let watch = SignInWatch()
  watch.standardError(Data(output.utf8))
  #expect(watch.url == nil)
}
@Test func theCommandsOwnOutputNeverOffersALink() {
  let watch = SignInWatch()
  // A build on the machine printing the prompt, on either stream.
  watch.standardOutput(Data((prompt + "\n").utf8))
  watch.standardError(Data((prompt + "\n").utf8))
  #expect(watch.url == nil)
}
@Test func theLinkGoesOnceTheConnectionGoesOn() {
  let reports = Reports()
  let watch = SignInWatch(report: reports.record)
  watch.standardError(Data((prompt + "\n").utf8))
  watch.standardError(Data("\r\n".utf8))
  #expect(watch.url != nil)
  watch.standardOutput(Data("switching\n".utf8))
  #expect(watch.url == nil)
  #expect(reports.all == [link, nil])
}
@Test func theLinkGoesWhenTheConnectionEnds() {
  let reports = Reports()
  let watch = SignInWatch(report: reports.record)
  watch.standardError(Data((prompt + "\n").utf8))
  watch.finish()
  #expect(reports.all == [link, nil])
}
@Test func terminalLineEndingsAreRead() {
  let watch = SignInWatch()
  watch.standardError(Data((prompt.replacingOccurrences(of: "\n", with: "\r\n") + "\r\n").utf8))
  #expect(watch.url?.host == "login.tailscale.com")
}
@Test func aStepHeldByTailscaleWaitsAndCarriesOnOnceSignedIn() throws {
  let reports = Reports()
  let log = OutputBuffer()
  let script = "printf '%s\\n' \(shellQuote(prompt)) >&2; sleep 1; echo switched"
  try Deployment.run(
    [
      DeploymentStep(label: "ssh", command: Command("/bin/sh", ["-c", script])),
      DeploymentStep(label: "after", command: Command("/bin/echo", ["after"])),
    ], cancel: Cancellation(), signIn: reports.record, output: log.append)
  #expect(reports.all == [link, nil])
  #expect(log.text.contains("switched\n") && log.text.contains("after\n"))
}
