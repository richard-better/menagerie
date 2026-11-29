import AppKit
import CoreText
import MenagerieCore
import SwiftUI

@MainActor final class TerminalGridView: NSView {
  var transport: PTYSession?
  /// Where the "Use Option as Meta key" preference is read, at each keystroke.
  var defaults = UserDefaults.standard
  static let optionAsMetaKey = "terminal.optionAsMeta"
  private(set) var pasteNotice: String? {
    didSet { if pasteNotice != oldValue { onPasteNotice?(pasteNotice) } }
  }
  /// Told when a paste is refused or the refusal clears, to show it outside the grid.
  var onPasteNotice: ((String?) -> Void)?
  private static let help =
    "Select text with the mouse and press Command-C to copy. Paste with Command-V. Command-click a web address to open it."
  static let fontSizeKey = "terminal.fontSize"
  static let defaultFontSize: CGFloat = 12
  /// The gap between the grid and the view's edges.
  static let inset: CGFloat = 10
  private var frameState = TerminalFrame()
  private var revision: UInt64 = 0
  private var timer: Timer?
  private var selection: (start: Int, end: Int)?
  /// The web addresses on screen, found when first asked for after a frame.
  private var links: [TerminalLink]?
  /// The link under the pointer while Command is held, drawn underlined.
  private var hovered: TerminalLink? {
    didSet {
      guard hovered != oldValue else { return }
      needsDisplay = true
      (hovered == nil ? NSCursor.arrow : NSCursor.pointingHand).set()
    }
  }
  private func link(at point: NSPoint) -> TerminalLink? {
    guard bounds.contains(point) else { return nil }
    if links == nil { links = frameState.links() }
    let cell = cell(at: point)
    return links?.first { $0.contains(cell) }
  }
  /// Command turns the address under the pointer into a link, as in Terminal.
  private func updateHover(command: Bool) {
    guard command, let window else {
      hovered = nil
      return
    }
    hovered = link(at: convert(window.mouseLocationOutsideOfEventStream, from: nil))
  }
  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    trackingAreas.forEach(removeTrackingArea)
    addTrackingArea(
      NSTrackingArea(
        rect: .zero,
        options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
        owner: self))
  }
  override func mouseMoved(with event: NSEvent) {
    updateHover(command: event.modifierFlags.contains(.command))
  }
  override func mouseExited(with event: NSEvent) { hovered = nil }
  override func flagsChanged(with event: NSEvent) {
    updateHover(command: event.modifierFlags.contains(.command))
    super.flagsChanged(with: event)
  }
  /// Opens a link in the browser; tests put their own here.
  var openLink: (URL) -> Void = { NSWorkspace.shared.open($0) }
  private var menuLink: URL?
  override func menu(for event: NSEvent) -> NSMenu? {
    guard let link = link(at: convert(event.locationInWindow, from: nil)) else { return nil }
    menuLink = link.url
    let menu = NSMenu()
    menu.addItem(withTitle: "Open Link", action: #selector(openMenuLink), keyEquivalent: "")
      .target = self
    menu.addItem(withTitle: "Copy Link", action: #selector(copyMenuLink), keyEquivalent: "")
      .target = self
    return menu
  }
  @objc private func openMenuLink() { if let menuLink { openLink(menuLink) } }
  @objc private func copyMenuLink() {
    guard let menuLink else { return }
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(menuLink.absoluteString, forType: .string)
  }
  private var font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
  private var cellWidth: CGFloat = 7
  private var cellHeight: CGFloat = 16
  private var focused = false
  private static let fontNames = [
    "JetBrainsMono Nerd Font Mono", "JetBrainsMono Nerd Font", "Symbols Nerd Font Mono", "Menlo",
  ]
  static let background = NSColor(hex: 0x0e1311)
  static let foreground = NSColor(hex: 0xf0eee8)
  /// The terminal's font at the size the owner set, with Nerd Font symbols
  /// cascading in; the sync log uses it too.
  static func font(size: CGFloat) -> NSFont {
    let fonts = fontNames.compactMap { NSFont(name: $0, size: size) }
    let first = fonts.first ?? NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
    let descriptor = first.fontDescriptor.addingAttributes([
      .cascadeList: fonts.dropFirst().map(\.fontDescriptor)
    ])
    return NSFont(descriptor: descriptor, size: size) ?? first
  }
  override var isFlipped: Bool { true }
  override var acceptsFirstResponder: Bool { true }
  override init(frame: NSRect) {
    super.init(frame: frame)
    let size = CGFloat(UserDefaults.standard.double(forKey: Self.fontSizeKey))
    setFont(size: size > 0 ? size : Self.defaultFontSize)
    clipsToBounds = true
    setContentHuggingPriority(.defaultLow, for: .vertical)
    setContentHuggingPriority(.defaultLow, for: .horizontal)
    setAccessibilityElement(true)
    setAccessibilityRole(.textArea)
    setAccessibilityLabel("Terminal")
    setAccessibilityHelp(
      Self.help)
  }
  /// Sets the grid's font and derives the cell size from its metrics.
  private func setFont(size: CGFloat) {
    font = Self.font(size: size)
    cellWidth = ceil(("M" as NSString).size(withAttributes: [.font: font]).width * 100) / 100
    cellHeight = ceil(font.ascender - font.descender + font.leading)
    resizeTerminal()
    needsDisplay = true
  }
  var fontSize: CGFloat { font.pointSize }
  @objc func zoomIn(_ sender: Any?) { zoom(to: fontSize + 1) }
  @objc func zoomOut(_ sender: Any?) { zoom(to: fontSize - 1) }
  @objc func zoomReset(_ sender: Any?) { zoom(to: Self.defaultFontSize) }
  private func zoom(to size: CGFloat) {
    let size = min(36, max(8, size))
    defaults.set(Double(size), forKey: Self.fontSizeKey)
    setFont(size: size)
  }
  override func becomeFirstResponder() -> Bool {
    focused = true
    needsDisplay = true
    return true
  }
  override func resignFirstResponder() -> Bool {
    focused = false
    needsDisplay = true
    return true
  }
  convenience init() { self.init(frame: NSRect(x: 0, y: 0, width: 700, height: 450)) }
  required init?(coder: NSCoder) { nil }
  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    timer?.invalidate()
    timer = nil
    keyObservers = []
    if window != nil {
      let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
        MainActor.assumeIsolated { self?.receiveFrame() }
      }
      self.timer = timer
      RunLoop.main.add(timer, forMode: .common)
      window?.makeFirstResponder(self)
      resizeTerminal()
      for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
        keyObservers.append(
          NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) {
            [weak self] _ in MainActor.assumeIsolated { self?.needsDisplay = true }
          })
      }
    }
  }
  private var keyObservers: [any NSObjectProtocol] = [] {
    willSet { keyObservers.forEach(NotificationCenter.default.removeObserver) }
  }
  private func receiveFrame() {
    guard let (revision, frame) = transport?.output.latest(after: revision) else { return }
    self.revision = revision
    show(frame)
  }
  /// Draws `frame` as the screen.
  func show(_ frame: TerminalFrame) {
    frameState = frame
    links = nil
    if hovered != nil { updateHover(command: NSEvent.modifierFlags.contains(.command)) }
    needsDisplay = true
    setAccessibilityValue(frame.text)
  }
  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    resizeTerminal()
  }
  private func resizeTerminal() {
    let size = TerminalInput.fit(
      width: bounds.width, height: bounds.height, cellWidth: cellWidth, cellHeight: cellHeight)
    transport?.resize(columns: size.columns, rows: size.rows)
  }
  private func color(_ rgb: UInt32) -> NSColor {
    NSColor(
      srgbRed: CGFloat(rgb >> 16 & 255) / 255, green: CGFloat(rgb >> 8 & 255) / 255,
      blue: CGFloat(rgb & 255) / 255, alpha: 1)
  }
  override func draw(_ dirtyRect: NSRect) {
    Self.background.setFill()
    dirtyRect.intersection(bounds).fill()
    for run in frameState.runs {
      let inverse = run.flags & 16 != 0
      let fg = inverse ? run.background ?? 0x0e1311 : run.foreground ?? 0xf0eee8
      let bg = inverse ? run.foreground ?? 0xf0eee8 : run.background
      var styledFont = font
      if run.flags & 1 != 0 {
        styledFont = NSFontManager.shared.convert(styledFont, toHaveTrait: .boldFontMask)
      }
      if run.flags & 2 != 0 {
        styledFont = NSFontManager.shared.convert(styledFont, toHaveTrait: .italicFontMask)
      }
      let attributes: [NSAttributedString.Key: Any] = [
        .font: styledFont,
        .foregroundColor: color(fg).withAlphaComponent(run.flags & 4 != 0 ? 0.5 : 1),
      ]
      for glyph in run.glyphs {
        let rect = NSRect(
          x: Self.inset + CGFloat(glyph.column) * cellWidth,
          y: Self.inset + CGFloat(glyph.row) * cellHeight,
          width: CGFloat(glyph.width) * cellWidth, height: cellHeight)
        guard dirtyRect.intersects(rect) else { continue }
        if let bg {
          color(bg).setFill()
          rect.fill()
        }
        if let selection {
          let index = glyph.row * frameState.columns + glyph.column
          if index + glyph.width - 1 >= min(selection.start, selection.end)
            && index <= max(selection.start, selection.end)
          {
            color(0x33413a).setFill()
            rect.fill()
          }
        }
        guard run.flags & 32 == 0 else { continue }
        if glyph.text != " ", let context = NSGraphicsContext.current?.cgContext {
          let line = CTLineCreateWithAttributedString(
            NSAttributedString(string: glyph.text, attributes: attributes))
          context.saveGState()
          context.clip(to: rect)
          context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
          context.textPosition = CGPoint(x: rect.minX, y: rect.minY + font.ascender)
          CTLineDraw(line, context)
          context.restoreGState()
        }
        color(fg).setFill()
        if run.flags & 0x700 != 0 {
          NSRect(x: rect.minX, y: rect.maxY - 2, width: rect.width, height: 1).fill()
        }
        if run.flags & 64 != 0 {
          NSRect(x: rect.minX, y: rect.midY, width: rect.width, height: 1).fill()
        }
      }
    }
    if let hovered {
      Self.foreground.setFill()
      for range in hovered.cells {
        let row = range.lowerBound / frameState.columns
        let column = range.lowerBound % frameState.columns
        NSRect(
          x: Self.inset + CGFloat(column) * cellWidth,
          y: Self.inset + CGFloat(row + 1) * cellHeight - 2,
          width: CGFloat(range.count) * cellWidth, height: 1
        ).fill()
      }
    }
    if frameState.cursor != nil {
      // A filled block while typing goes here, a hollow one otherwise, as in Terminal.
      if focused && window?.isKeyWindow == true && markedText.isEmpty {
        color(0xc5dcc0).setFill()
        cursorRect.fill()
        if let cursor = frameState.cursor,
          let glyph = frameState.runs.lazy.flatMap(\.glyphs).first(where: {
            $0.row == cursor.row && $0.column == cursor.column
          }), glyph.text != " "
        {
          NSAttributedString(
            string: glyph.text, attributes: [.font: font, .foregroundColor: Self.background]
          ).draw(at: cursorRect.origin)
        }
      } else {
        color(0xc5dcc0).setStroke()
        NSBezierPath(rect: cursorRect.insetBy(dx: 0.5, dy: 0.5)).stroke()
      }
      if !markedText.isEmpty {
        let attributes: [NSAttributedString.Key: Any] = [
          .font: font, .foregroundColor: color(0xf0eee8),
          .underlineStyle: NSUnderlineStyle.single.rawValue,
        ]
        let marked = NSAttributedString(string: markedText, attributes: attributes)
        let origin = NSPoint(x: cursorRect.minX, y: cursorRect.minY)
        color(0x0e1311).setFill()
        NSRect(origin: origin, size: marked.size()).fill()
        marked.draw(at: origin)
      }
    }
  }
  var cursorRect: NSRect {
    guard let cursor = frameState.cursor else { return .zero }
    return NSRect(
      x: Self.inset + CGFloat(cursor.column) * cellWidth,
      y: Self.inset + CGFloat(cursor.row) * cellHeight, width: cellWidth, height: cellHeight)
  }
  private func cell(at point: NSPoint) -> Int {
    let column = max(0, min(frameState.columns - 1, Int((point.x - Self.inset) / cellWidth)))
    let row = max(0, min(frameState.rows - 1, Int((point.y - Self.inset) / cellHeight)))
    return row * frameState.columns + column
  }
  /// Where a press began; it becomes a selection only once the mouse drags.
  private var pressed: Int?
  override func mouseDown(with event: NSEvent) {
    window?.makeFirstResponder(self)
    let point = convert(event.locationInWindow, from: nil)
    if event.modifierFlags.contains(.command), let link = link(at: point) {
      openLink(link.url)
      return
    }
    pressed = cell(at: point)
    selection = nil
    needsDisplay = true
  }
  /// Sends the shell what was typed or pasted, back at the live screen.
  func send(_ bytes: Data) {
    transport?.scrollToBottom()
    transport?.input.enqueue(bytes)
  }
  private var scrolled: CGFloat = 0
  override func scrollWheel(with event: NSEvent) {
    // A trackpad reports points, a wheel lines.
    scrolled += event.hasPreciseScrollingDeltas ? event.scrollingDeltaY / cellHeight : event.deltaY
    let rows = Int(scrolled)
    guard rows != 0 else { return }
    scrolled -= CGFloat(rows)
    // The selection marks cells of the view, not of the text that moves under it.
    selection = nil
    transport?.scroll(rows: -rows)
  }
  override func mouseDragged(with event: NSEvent) {
    let index = cell(at: convert(event.locationInWindow, from: nil))
    if selection == nil, let pressed { selection = (pressed, index) }
    selection?.end = index
    needsDisplay = true
    if let selection {
      setAccessibilitySelectedText(
        frameState.selectedText(from: selection.start, through: selection.end))
    }
  }
  @objc func copy(_ sender: Any?) {
    guard let selection else { return }
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(
      frameState.selectedText(from: selection.start, through: selection.end), forType: .string)
  }
  @objc func paste(_ sender: Any?) {
    guard let text = NSPasteboard.general.string(forType: .string) else { return }
    pasteText(text)
  }
  func pasteText(_ text: String) {
    pasteNotice = TerminalInput.pasteRejection(text)
    needsDisplay = true
    setAccessibilityHelp(
      pasteNotice ?? Self.help
    )
    if pasteNotice != nil {
      NSAccessibility.post(element: self, notification: .valueChanged)
      return
    }
    send(TerminalInput.paste(text, bracketed: frameState.bracketedPaste))
  }
  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    guard event.modifierFlags.contains(.command) else {
      return super.performKeyEquivalent(with: event)
    }
    switch event.charactersIgnoringModifiers?.lowercased() {
    case "c":
      copy(nil)
      return true
    case "v":
      paste(nil)
      return true
    case "a":
      selection = (0, frameState.columns * frameState.rows - 1)
      needsDisplay = true
      return true
    default: return super.performKeyEquivalent(with: event)
    }
  }
  private static let specialKeys: [UInt16: String] = [
    123: "left", 124: "right", 125: "down", 126: "up", 36: "enter", 76: "enter", 51: "backspace",
    48: "tab", 53: "escape", 115: "home", 119: "end", 117: "delete", 116: "pageup",
    121: "pagedown",
  ]
  /// Text composed by a dead key or an input method, shown at the cursor until committed.
  var markedText = ""
  override func keyDown(with event: NSEvent) {
    let flags = event.modifierFlags
    let meta = defaults.bool(forKey: Self.optionAsMetaKey) && flags.contains(.option)
    // Named keys, control chords and Meta bypass composition; everything else goes
    // through the input system, so ⌥ composes the layout's characters (⌥V is @ on a
    // Hungarian keyboard), dead keys combine and input methods work.
    if Self.specialKeys[event.keyCode] != nil || flags.contains(.control) || meta
      || inputContext == nil
    {
      sendDirectly(event, alt: meta)
    } else {
      interpretKeyEvents([event])
    }
  }
  func sendDirectly(_ event: NSEvent, alt: Bool) {
    let flags = event.modifierFlags
    let name = Self.specialKeys[event.keyCode] ?? event.charactersIgnoringModifiers ?? ""
    if let bytes = TerminalInput.key(
      name, text: alt ? event.charactersIgnoringModifiers : event.characters,
      control: flags.contains(.control), alt: alt, command: flags.contains(.command),
      applicationCursor: frameState.applicationCursor)
    {
      send(bytes)
    }
  }
  override func accessibilityValue() -> Any? { frameState.text }
}
