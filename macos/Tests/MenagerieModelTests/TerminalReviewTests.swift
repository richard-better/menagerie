import AppKit
import Foundation
import Testing

@testable import Menagerie
@testable import MenagerieCore

@MainActor @Test func reopeningTerminalReusesLiveShellAndReplacesFinishedShell() async throws {
  let model = Model()
  model.fleet = try Fleet.parse("version: 1\nmachines: {test: {agent: 'http://localhost:9184'}}")
  model.selected = "test"
  model.startTerminal(model.terminalID)
  let first = try #require(model.terminals[TerminalID("test")])
  model.startTerminal(model.terminalID)
  #expect(model.terminals[TerminalID("test")] === first)
  first.transport.stop()
  for _ in 0..<300 where !first.transport.finished { try await Task.sleep(for: .milliseconds(10)) }
  try #require(first.transport.finished)
  model.startTerminal(model.terminalID)
  #expect(model.terminals[TerminalID("test")] !== first)
  model.terminals[TerminalID("test")]?.transport.stop()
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

@MainActor @Test func refusedPastesReachTheSessionBanner() throws {
  let machine = try Fleet.parse("version: 1\nmachines: {test: {}}").machines["test"]!
  let session = TerminalSession(machine: machine, name: "test")
  defer { session.transport.stop() }
  let view = session.view
  view.pasteText(String(repeating: "a", count: TerminalInput.pasteLimit + 1))
  #expect(session.pasteNotice?.hasPrefix("Not pasted") == true)
  view.pasteText("ok")
  #expect(session.pasteNotice == nil)
}

@MainActor @Test func zoomChangesTheFontWithinLimitsAndRemembersIt() {
  let view = TerminalGridView()
  view.defaults = UserDefaults(suiteName: UUID().uuidString)!
  view.zoomReset(nil)
  view.zoomIn(nil)
  #expect(view.fontSize == TerminalGridView.defaultFontSize + 1)
  #expect(view.defaults.double(forKey: TerminalGridView.fontSizeKey) == 13)
  for _ in 0..<40 { view.zoomOut(nil) }
  #expect(view.fontSize == 8)
}

@MainActor @Test func commandClickOpensTheWebAddressUnderThePointer() throws {
  let window = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 600, height: 300), styleMask: .titled,
    backing: .buffered, defer: true)
  let view = TerminalGridView()
  window.contentView = view
  var opened: [URL] = []
  view.openLink = { opened.append($0) }
  let screen = try GhosttyScreen(columns: 60, rows: 5)
  screen.write("open https://github.com/login/device now")
  view.show(screen.snapshot())
  // The cursor's cell gives the grid's metrics: it sits at column 40.
  let cell = view.cursorRect
  let width = cell.width
  func click(column: Int, flags: NSEvent.ModifierFlags) {
    let point = NSPoint(
      x: cell.minX + (CGFloat(column - 40) + 0.5) * width, y: view.bounds.height - cell.midY)
    let event = NSEvent.mouseEvent(
      with: .leftMouseDown, location: point, modifierFlags: flags, timestamp: 0,
      windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    view.mouseDown(with: event)
  }
  click(column: 12, flags: [])
  click(column: 2, flags: .command)
  #expect(opened.isEmpty)
  click(column: 12, flags: .command)
  #expect(opened == [URL(string: "https://github.com/login/device")!])
  let menu = view.menu(
    for: NSEvent.mouseEvent(
      with: .rightMouseDown,
      location: NSPoint(x: cell.minX - 28.5 * width, y: view.bounds.height - cell.midY),
      modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil,
      eventNumber: 0, clickCount: 1, pressure: 1)!)
  #expect(menu?.items.map(\.title) == ["Open Link", "Copy Link"])
}
