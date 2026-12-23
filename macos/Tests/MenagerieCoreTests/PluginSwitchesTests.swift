import Foundation
import Testing

@testable import MenagerieCore

@Test func aPluginTurnedOffIsListedForTheAgent() throws {
  let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: folder) }
  let switches = PluginSwitches(path: folder.appending(path: "state/off.json").path)
  #expect(try switches.off().isEmpty)
  try switches.turn("nix", on: false)
  try switches.turn("backup", on: false)
  #expect(
    try JSONDecoder().decode([String].self, from: Data(contentsOf: URL(filePath: switches.path)))
      == ["backup", "nix"])
  try switches.turn("nix", on: true)
  #expect(try switches.off() == ["backup"])
}
