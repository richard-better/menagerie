import AppKit

extension TerminalGridView: @MainActor NSTextInputClient {
  func insertText(_ string: Any, replacementRange: NSRange) {
    let text = (string as? NSAttributedString)?.string ?? string as? String ?? ""
    markedText = ""
    needsDisplay = true
    guard !text.isEmpty else { return }
    transport?.input.enqueue(Data(text.utf8))
  }
  override func doCommand(by selector: Selector) {
    // Keys the input system maps to editing commands still belong to the shell.
    if let event = NSApp.currentEvent, event.type == .keyDown { sendDirectly(event, alt: false) }
  }
  func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
    markedText = (string as? NSAttributedString)?.string ?? string as? String ?? ""
    needsDisplay = true
  }
  func unmarkText() {
    markedText = ""
    needsDisplay = true
  }
  func selectedRange() -> NSRange { NSRange(location: NSNotFound, length: 0) }
  func markedRange() -> NSRange {
    markedText.isEmpty
      ? NSRange(location: NSNotFound, length: 0)
      : NSRange(location: 0, length: (markedText as NSString).length)
  }
  func hasMarkedText() -> Bool { !markedText.isEmpty }
  func attributedSubstring(forProposedRange range: NSRange, actualRange: NSRangePointer?)
    -> NSAttributedString?
  { nil }
  func validAttributesForMarkedText() -> [NSAttributedString.Key] { [] }
  func firstRect(forCharacterRange range: NSRange, actualRange: NSRangePointer?) -> NSRect {
    // Input method candidate windows open under the cursor.
    let rect = cursorRect
    return window?.convertToScreen(convert(rect, to: nil)) ?? rect
  }
  func characterIndex(for point: NSPoint) -> Int { NSNotFound }
}
