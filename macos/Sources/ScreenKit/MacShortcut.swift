import rootshellVNC

/// A shortcut every Mac comes with, for a button of its own.
public enum MacShortcut: Sendable {
  case missionControl, applicationWindows, spaceLeft, spaceRight, spotlight

  /// The modifier and the key, as VNC names them.
  var keys: (modifier: UInt32, key: UInt32) {
    let control = KeyboardInputHandler.keysymControlL
    return switch self {
    case .missionControl: (control, KeyboardInputHandler.keysymUp)
    case .applicationWindows: (control, KeyboardInputHandler.keysymDown)
    case .spaceLeft: (control, KeyboardInputHandler.keysymLeft)
    case .spaceRight: (control, KeyboardInputHandler.keysymRight)
    case .spotlight: (KeyboardInputHandler.keysymSuperL, 0x20)
    }
  }
}

extension ScreenConnection {
  public func press(_ shortcut: MacShortcut) {
    let (modifier, key) = shortcut.keys
    session.sendKeyEvent(downFlag: true, key: modifier)
    session.sendKeyEvent(downFlag: true, key: key)
    Task {
      // Held a moment: a burst can be over before the Mac looks at the modifier.
      try? await Task.sleep(for: .milliseconds(75))
      session.sendKeyEvent(downFlag: false, key: key)
      session.sendKeyEvent(downFlag: false, key: modifier)
    }
  }
}
