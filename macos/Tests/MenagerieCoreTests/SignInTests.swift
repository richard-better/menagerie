import Foundation
import Synchronization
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
@Test func aStepHeldByTailscaleWaitsAndCarriesOnOnceSignedIn() throws {
  let buffer = OutputBuffer()
  let held = Mutex(URL?.none)
  let script = "printf '%s\\n' \(shellQuote(prompt)); sleep 1; echo switched"
  try Deployment.run(
    [
      DeploymentStep(label: "ssh", command: Command("/bin/sh", ["-c", script])),
      DeploymentStep(label: "after", command: Command("/bin/echo", ["after"])),
    ], cancel: Cancellation(),
    output: { chunk in
      buffer.append(chunk)
      if let url = buffer.signIn { held.withLock { $0 = url } }
    })
  #expect(held.withLock { $0 }?.absoluteString == "https://login.tailscale.com/a/abc123")
  #expect(buffer.signIn == nil)
  #expect(buffer.text.contains("switched\n") && buffer.text.contains("after\n"))
}
@Test func signInWatchForgetsThePromptOnceTheConnectionGoesOn() {
  let watch = SignInWatch()
  watch.scan(prompt + "\n")
  #expect(watch.url != nil)
  watch.scan("\r\n")
  #expect(watch.url != nil)
  watch.scan("building…\n")
  #expect(watch.url == nil)
  // A later prompt is found again.
  #expect(watch.scan(prompt + "\n") != nil)
}
@Test func aPromptFollowedInTheSameChunkIsNotPending() {
  let watch = SignInWatch()
  #expect(watch.scan(prompt + "\nbuilding…\n") == nil)
  #expect(watch.url == nil)
}
@Test func signInWatchReadsTerminalLineEndings() {
  let output = prompt.replacingOccurrences(of: "\n", with: "\r\n") + "\r\n"
  #expect(SignInWatch().scan(output)?.host == "login.tailscale.com")
}
