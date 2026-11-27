import AppKit
import Foundation
import Testing

@testable import Menagerie
@testable import MenagerieCore

@MainActor @Test func reopeningTerminalReusesLiveShellAndReplacesFinishedShell() async throws {
  let model = Model()
  model.fleet = try Fleet.parse("version: 1\nmachines: {test: {agent: 'http://localhost:9184'}}")
  model.selected = "test"
  model.startTerminal(model.selected)
  let first = try #require(model.terminals["test"])
  model.startTerminal(model.selected)
  #expect(model.terminals["test"] === first)
  first.transport.stop()
  for _ in 0..<300 where !first.transport.finished { try await Task.sleep(for: .milliseconds(10)) }
  try #require(first.transport.finished)
  model.startTerminal(model.selected)
  #expect(model.terminals["test"] !== first)
  model.terminals["test"]?.transport.stop()
}

@MainActor @Test func oversizedPasteSendsNothingAndShowsItsSize() {
  let view = TerminalGridView()
  let transport = PTYSession()
  view.transport = transport
  view.pasteText(String(repeating: "a", count: TerminalInput.pasteLimit + 1))
  #expect(transport.input.pendingBytes == 0)
  #expect(view.pasteNotice == "Not pasted: 257 KB is more than the 256 KB limit.")
  view.pasteText("safe")
  #expect(transport.input.first() == Data("safe".utf8) && view.pasteNotice == nil)
}

@MainActor private func typing(
  _ characters: String, ignoringModifiers: String, flags: NSEvent.ModifierFlags = [],
  keyCode: UInt16 = 9, optionAsMeta: Bool = false
) -> Data? {
  let window = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: .titled,
    backing: .buffered, defer: true)
  let view = TerminalGridView()
  let defaults = UserDefaults(suiteName: UUID().uuidString)!
  defaults.set(optionAsMeta, forKey: TerminalGridView.optionAsMetaKey)
  view.defaults = defaults
  let transport = PTYSession()
  view.transport = transport
  window.contentView = view
  let event = NSEvent.keyEvent(
    with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
    context: nil, characters: characters, charactersIgnoringModifiers: ignoringModifiers,
    isARepeat: false, keyCode: keyCode)!
  view.keyDown(with: event)
  return transport.input.first()
}

@MainActor @Test func optionComposesLayoutCharactersUnlessItIsMeta() {
  // ⌥V types @ on Hungarian and similar layouts.
  #expect(typing("@", ignoringModifiers: "v", flags: .option) == Data("@".utf8))
  #expect(
    typing("@", ignoringModifiers: "v", flags: .option, optionAsMeta: true)
      == Data("\u{1b}v".utf8))
  #expect(typing("a", ignoringModifiers: "a") == Data("a".utf8))
  #expect(typing("\r", ignoringModifiers: "\r", keyCode: 36) == Data("\r".utf8))
}
