import Foundation
import Testing

@testable import MenagerieCore

@Test func theBundledAgentIsReadFromItsLaunchdJob() throws {
  let folder = URL(filePath: #filePath).deletingLastPathComponent()
    .appending(path: "../../LaunchAgents").standardizedFileURL
  let name = "me.richardb.menagerie.agent.plist"
  let agent = try #require(
    BundledAgent(
      plist: name, data: Data(contentsOf: folder.appending(path: name)),
      app: URL(filePath: "/Applications/Menagerie.app")))
  #expect(agent.port == 9184)
  #expect(name == agent.label + ".plist")
  #expect(agent.program.path == "/Applications/Menagerie.app/Contents/MacOS/menagerie-agent")
}

@Test(arguments: [
  ("{}", PublishedAgent.State.off),
  (#"{"TCP":{"443":{"HTTPS":true}}}"#, .off),
  (
    #"{"TCP":{"9184":{"HTTP":true}},"Web":{"mac.example.ts.net:9184":{"Handlers":{"/":{"Proxy":"http://127.0.0.1:9184"}}}}}"#,
    .on
  ),
  // Someone else's use of the port is neither the agent nor free.
  (
    #"{"TCP":{"9184":{"HTTP":true}},"Web":{"mac.example.ts.net:9184":{"Handlers":{"/":{"Proxy":"http://127.0.0.1:3000"}}}}}"#,
    .taken
  ),
  (#"{"TCP":{"9184":{"TCPForward":"127.0.0.1:22"}}}"#, .taken),
])
func aPublishedAgentIsToldFromOtherUsesOfItsPort(
  json: String, state: PublishedAgent.State
) throws {
  #expect(try PublishedAgent(port: 9184).state(from: Data(json.utf8)) == state)
}
