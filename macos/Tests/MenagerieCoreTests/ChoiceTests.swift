import Foundation
import Testing

@testable import FleetKit
@testable import MenagerieCore

private func listing(_ options: String, _ subjects: String) -> String {
  "motd\nmenagerie-choice\n{\"version\": 1, \"options\": [\(options)], \"subjects\": [\(subjects)]}"
}

@Test func aListingLetsInOnlyWhatCanGoBackAsAnArgument() throws {
  let de = #"{"id": "de", "label": "Germany"}"#
  let list = try ChoiceList.parse(
    listing(de, #"{"id": "1", "label": "Mac", "option": "de"}, {"id": "2", "label": "TV"}"#))
  #expect(list.subjects.map(\.option) == ["de", nil])
  for bad in [
    listing(de + "," + de, ""), listing(#"{"id": "-x", "label": "a"}"#, ""),
    listing(#"{"id": "a\nb", "label": "a"}"#, ""), listing(#"{"id": "a", "label": "\u202ea"}"#, ""),
    #"{"version": 1, "options": [], "subjects": []}"#, "menagerie-choice\nsorry",
  ] {
    #expect(throws: FleetError.self) { try ChoiceList.parse(bad) }
  }
}

/// The NordVPN example's own scripts, with a gateway and a Tailscale that only
/// remember what they are told.
@Test func theCountryExampleChangesOneDeviceAndSaysWhatIsSo() async throws {
  let folder = FileManager.default.temporaryDirectory.appending(path: "it's \(UUID().uuidString)")
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: folder) }
  func program(_ name: String, _ text: String) throws {
    let file = folder.appending(path: name)
    try Data("#!/bin/sh\n\(text)\n".utf8).write(to: file)
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
  }
  try program(
    "shared",
    #"""
    cd "$(dirname "$0")"
    case $1 in
      list) cat routes ;;
      set) case $3 in Germany|Japan|off) echo "$2 $3" >routes ;; *) echo 'no such country' >&2; exit 2 ;; esac ;;
    esac
    """#)
  try program(
    "tailscale",
    "printf '100.70.0.1 macbook me@ macOS -\\n100.70.0.2 phone me@ iOS -\\n100.70.0.9 nordvpn me@ linux -\\n'"
  )
  try Data("100.70.0.1 Japan\n".utf8).write(to: folder.appending(path: "routes"))
  let example = URL(filePath: #filePath).appending(
    path: "../../../../examples/plugins/nord-country"
  )
  .standardized
  struct Manifest: Decodable { var choice: ChoicePlugin.Definition }
  func text(_ name: String) throws -> String {
    try String(contentsOf: example.appending(path: name), encoding: .utf8)
  }
  let plugin = ChoicePlugin(
    id: "nord-country",
    definition: try JSONDecoder().decode(Manifest.self, from: Data(text("plugin.json").utf8))
      .choice,
    machine: "box", scripts: ["./list.sh": try text("list.sh"), "./set.sh": try text("set.sh")],
    settings: ["checkout": folder.path])
  let path = folder.path + ":/usr/bin:/bin"
  let runner = ChoiceRunner { input in
    var command = Command("/bin/sh", ["-s"], input: Data(input.utf8))
    command.environment = ["PATH": path]
    return try Runner.run(command)
  }
  let before = try await runner(.list, plugin)
  #expect(before.options.map(\.id) == ["Germany", "Japan", "off"])
  #expect(before.subjects.map(\.label) == ["macbook", "phone"])
  #expect(before.subjects.map(\.option) == ["Japan", "off"])
  let after = try await runner(.choose(option: "Germany", subject: "100.70.0.2"), plugin)
  #expect(after.subjects.map(\.option) == ["off", "Germany"])
  await #expect(throws: FleetError.self) {
    try await runner(.choose(option: "$(touch x)", subject: "100.70.0.2"), plugin)
  }
  #expect(!FileManager.default.fileExists(atPath: folder.appending(path: "x").path))
}

/// An apostrophe that carries an accent is one character to Swift, and still an
/// apostrophe to a shell.
@Test func quotingHoldsWhateverAnApostropheCarries() throws {
  for text in ["'\u{301}; echo out #", "a'b", "'", "\u{200d}'\u{200d}", "'\u{fe0f}$(echo out)'"] {
    let result = try Runner.run(Command("/bin/sh", ["-c", "printf %s " + shellQuote(text)]))
    #expect(Array(result.output.utf8) == Array(text.utf8))
  }
}
