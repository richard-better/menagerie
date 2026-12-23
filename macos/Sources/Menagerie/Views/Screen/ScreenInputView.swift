import AppKit
import ScreenKit

/// Sends this Mac's pointer and keyboard to the screen drawn under it. The
/// library draws on the Mac but takes input only on iPhone and iPad.
final class ScreenInputView: NSView {
  private let session: VNCSession
  private let pointer: TouchInputHandler
  /// The mouse buttons held, as the protocol's mask.
  private var buttons: UInt8 = 0
  /// What each key held down was sent as, so letting go releases the same.
  private var pressed: [UInt16: ScreenKeys] = [:]
  private var modifiers: [UInt16: UInt32] = [:]
  /// Scrolling too small to have made a whole pixel yet.
  private var scrolled = CGSize.zero

  init(session: VNCSession) {
    self.session = session
    pointer = TouchInputHandler(
      sendPointerEvent: { session.sendPointerEvent(buttonMask: $0, x: $1, y: $2) },
      sendScrollEvent: { session.sendScrollEvent($0) },
      sendGestureEvent: { session.sendGestureEvent($0) })
    super.init(frame: .zero)
    addTrackingArea(
      NSTrackingArea(
        rect: .zero, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect, .cursorUpdate],
        owner: self))
    NotificationCenter.default.addObserver(
      self, selector: #selector(releaseAll), name: NSWindow.didResignKeyNotification, object: nil)
    setAccessibilityElement(true)
    setAccessibilityRole(.group)
    setAccessibilityLabel("Remote screen")
  }
  @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
  override var isFlipped: Bool { true }
  override var acceptsFirstResponder: Bool { true }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func viewDidMoveToWindow() {
    window?.makeFirstResponder(self)
  }
  override func resignFirstResponder() -> Bool {
    releaseAll()
    return true
  }

  // MARK: Pointer

  private var fit: ScreenFit? {
    ScreenFit(
      size: CGSize(width: session.framebufferWidth, height: session.framebufferHeight), in: bounds)
  }
  private func send(_ event: NSEvent) {
    guard let pixel = fit?.pixel(at: convert(event.locationInWindow, from: nil)) else { return }
    session.sendPointerEvent(buttonMask: buttons, x: pixel.x, y: pixel.y)
  }
  private func press(_ button: UInt8, _ event: NSEvent) {
    // A press beside the picture is not on the other screen.
    guard fit?.frame.contains(convert(event.locationInWindow, from: nil)) == true else { return }
    window?.makeFirstResponder(self)
    buttons |= button
    send(event)
  }
  private func release(_ button: UInt8, _ event: NSEvent) {
    guard buttons & button != 0 else { return }
    buttons &= ~button
    send(event)
  }
  override func mouseMoved(with event: NSEvent) {
    showCursor(event)
    send(event)
  }
  override func mouseDown(with event: NSEvent) { press(TouchInputHandler.leftButton, event) }
  override func mouseDragged(with event: NSEvent) { send(event) }
  override func mouseUp(with event: NSEvent) { release(TouchInputHandler.leftButton, event) }
  override func rightMouseDown(with event: NSEvent) { press(TouchInputHandler.rightButton, event) }
  override func rightMouseDragged(with event: NSEvent) { send(event) }
  override func rightMouseUp(with event: NSEvent) { release(TouchInputHandler.rightButton, event) }
  override func otherMouseDown(with event: NSEvent) { press(TouchInputHandler.middleButton, event) }
  override func otherMouseDragged(with event: NSEvent) { send(event) }
  override func otherMouseUp(with event: NSEvent) { release(TouchInputHandler.middleButton, event) }
  override func scrollWheel(with event: NSEvent) {
    guard let pixel = fit?.pixel(at: convert(event.locationInWindow, from: nil)) else { return }
    guard event.hasPreciseScrollingDeltas else {
      pointer.handleScroll(x: pixel.x, y: pixel.y, steps: Int(event.scrollingDeltaY.rounded()))
      return
    }
    scrolled.width += event.scrollingDeltaX
    scrolled.height += event.scrollingDeltaY
    let whole = (x: scrolled.width.rounded(.towardZero), y: scrolled.height.rounded(.towardZero))
    scrolled.width -= whole.x
    scrolled.height -= whole.y
    pointer.handleScroll(
      x: pixel.x, y: pixel.y, pointDeltaX: Int32(whole.x), pointDeltaY: Int32(whole.y),
      scrollPhase: event.phase.contains(.began)
        ? .began
        : event.phase.contains(.ended)
          ? .ended
          : event.phase.contains(.cancelled)
            ? .cancelled
            : event.phase.contains(.mayBegin)
              ? .mayBegin : event.phase.contains(.changed) ? .changed : .none,
      momentumPhase: event.momentumPhase.contains(.began)
        ? .began
        : event.momentumPhase.contains(.ended)
          ? .ended : event.momentumPhase.contains(.changed) ? .changed : .none)
  }
  override func cursorUpdate(with event: NSEvent) {
    showCursor(event)
  }
  /// Over the picture the other machine's pointer stands in for this Mac's.
  private func showCursor(_ event: NSEvent) {
    let inside = fit?.frame.contains(convert(event.locationInWindow, from: nil)) == true
    (inside && session.remoteCursor != nil ? Self.noCursor : .arrow).set()
  }
  private static let noCursor = NSCursor(
    image: NSImage(size: NSSize(width: 1, height: 1)), hotSpot: .zero)

  // MARK: Keyboard

  private var apple: Bool { session.serverUsesAppleModifierConvention }
  override func keyDown(with event: NSEvent) {
    let shift = event.modifierFlags.intersection(.shift)
    guard
      let keys = pressed[event.keyCode]
        ?? ScreenKeys(
          code: event.keyCode, typed: event.characters ?? "",
          base: event.characters(byApplyingModifiers: shift) ?? "", flags: event.modifierFlags,
          apple: apple)
    else { return }
    if let alt = keys.alt, pressed[event.keyCode] == nil {
      session.sendKeyEvent(downFlag: true, key: alt)
    }
    pressed[event.keyCode] = keys
    session.sendKeyEvent(downFlag: true, key: keys.key)
  }
  override func keyUp(with event: NSEvent) { release(event.keyCode) }
  private func release(_ code: UInt16) {
    guard let keys = pressed.removeValue(forKey: code) else { return }
    session.sendKeyEvent(downFlag: false, key: keys.key)
    if let alt = keys.alt { session.sendKeyEvent(downFlag: false, key: alt) }
  }
  override func flagsChanged(with event: NSEvent) {
    // A key held since before the window had the keyboard was never sent, and
    // neither is letting go of it.
    if !ScreenKeys.isHeld(event.keyCode, flags: event.modifierFlags) {
      if let held = modifiers.removeValue(forKey: event.keyCode) {
        session.sendKeyEvent(downFlag: false, key: held)
      }
    } else if modifiers[event.keyCode] == nil,
      let key = ScreenKeys.modifier(event.keyCode, apple: apple)
    {
      modifiers[event.keyCode] = key
      session.sendKeyEvent(downFlag: true, key: key)
    }
  }
  /// Shortcuts go to the other machine too, before this app's menus see them;
  /// only quitting and hiding stay here.
  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    guard event.type == .keyDown, window?.firstResponder === self,
      event.modifierFlags.contains(.command),
      !["q", "h"].contains(event.charactersIgnoringModifiers?.lowercased())
    else { return super.performKeyEquivalent(with: event) }
    keyDown(with: event)
    // macOS sends no key-up while Command is held.
    release(event.keyCode)
    return true
  }
  /// Lets go of everything held, which would stay held there otherwise.
  @objc private func releaseAll() {
    for code in Array(pressed.keys) { release(code) }
    for key in modifiers.values { session.sendKeyEvent(downFlag: false, key: key) }
    modifiers = [:]
  }
}
