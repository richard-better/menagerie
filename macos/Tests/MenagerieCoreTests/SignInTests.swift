import Foundation
import Testing

@testable import MenagerieCore

private let prompt = """
  # Tailscale SSH requires an additional check.
  # To authenticate, visit: https://login.tailscale.com/a/abc123
  """

@Test func signInWatchWaitsForTheWholeLinkAcrossChunks() {
  let watch = SignInWatch()
  let text = prompt + "\r\n"
  let split = text.index(text.endIndex, offsetBy: -6)
  #expect(watch.scan(String(text[..<split])) == nil)
  #expect(
    watch.scan(String(text[split...]))?.absoluteString == "https://login.tailscale.com/a/abc123")
}
@Test func signInWatchIgnoresOtherLinks() {
  let watch = SignInWatch()
  #expect(watch.scan("# To authenticate, visit: https://example.com/a\n") == nil)
}
@Test func aStepWaitingOnTailscaleStopsWithItsSignInLink() throws {
  let start = Date()
  let script = "printf '%s\\n' \(shellQuote(prompt)); sleep 30"
  #expect {
    try Deployment.run(
      [
        DeploymentStep(label: "ssh", command: Command("/bin/sh", ["-c", script])),
        DeploymentStep(label: "never", command: Command("/bin/echo", ["never"])),
      ], cancel: Cancellation(), output: { _ in })
  } throws: { error in
    (error as? SignInRequired)?.url.absoluteString == "https://login.tailscale.com/a/abc123"
  }
  #expect(Date().timeIntervalSince(start) < 5)
}
