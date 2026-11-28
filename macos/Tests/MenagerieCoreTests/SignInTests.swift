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
@Test(arguments: [
  "# Tailscale SSH requires an additional check.\n# To authenticate, visit: https://example.com/a/x\n",
  "# Tailscale SSH requires an additional check.\n# To authenticate, visit: https://login.tailscale.com.evil.example/a/x\n",
  "# Tailscale SSH requires an additional check.\n# To authenticate, visit: https://x@login.tailscale.com/a/x\n",
  "build: # Tailscale SSH requires an additional check.\nlog: # To authenticate, visit: https://login.tailscale.com/a/x\n",
  "# To authenticate, visit: https://login.tailscale.com/a/x\n",
])
func signInWatchIgnoresAnythingButTailscalesOwnPrompt(output: String) {
  #expect(SignInWatch().scan(output) == nil)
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
@Test func signInWatchReadsTerminalLineEndings() {
  let output = prompt.replacingOccurrences(of: "\n", with: "\r\n") + "\r\n"
  #expect(SignInWatch().scan(output)?.host == "login.tailscale.com")
}
