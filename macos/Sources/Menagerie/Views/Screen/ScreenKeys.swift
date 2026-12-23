import AppKit
import ScreenKit

/// A key press on this Mac as the keys the other machine is told of.
struct ScreenKeys: Equatable {
  /// Held around the key for this press alone.
  var alt: UInt32?
  var key: UInt32

  /// `apple` is whether the other machine is a Mac, which makes its own
  /// characters of Option. Anywhere else Option's characters are typed as they
  /// are here, and Option is Alt only with a key it makes nothing of.
  init?(code: UInt16, typed: String, base: String, flags: NSEvent.ModifierFlags, apple: Bool) {
    if let special = Self.special[code] {
      key = special
    } else {
      let chord = !flags.isDisjoint(with: [.control, .command])
      let composed = flags.contains(.option) && !chord && !apple && Self.isText(typed)
      guard let character = (composed || !(chord || flags.contains(.option)) ? typed : base).first
      else { return nil }
      key = KeyboardInputHandler.keysymForCharacter(character)
      if composed && typed != base { return }
    }
    if flags.contains(.option) && !apple { alt = KeyboardInputHandler.keysymAltL }
  }
  /// The keysym of a modifier key by its code. Option is left to the key
  /// pressed with it unless the other machine is a Mac; Caps Lock already
  /// shows in what is typed.
  static func modifier(_ code: UInt16, apple: Bool) -> UInt32? {
    switch code {
    case 56: KeyboardInputHandler.keysymShiftL
    case 60: KeyboardInputHandler.keysymShiftR
    case 59: KeyboardInputHandler.keysymControlL
    case 62: KeyboardInputHandler.keysymControlR
    case 55: KeyboardInputHandler.keysymSuperL
    case 54: KeyboardInputHandler.keysymSuperR
    case 58 where apple: KeyboardInputHandler.optionLeftKeysym(appleModifierConvention: true)
    case 61 where apple: KeyboardInputHandler.optionRightKeysym(appleModifierConvention: true)
    default: nil
    }
  }
  /// Whether the modifier key with this code is down, going by the flags. They
  /// have a bit for each side; an event made by a program may have only the
  /// modifier's own.
  static func isHeld(_ code: UInt16, flags: NSEvent.ModifierFlags) -> Bool {
    let sides: (flag: NSEvent.ModifierFlags, own: Int32, other: Int32)
    switch code {
    case 56: sides = (.shift, NX_DEVICELSHIFTKEYMASK, NX_DEVICERSHIFTKEYMASK)
    case 60: sides = (.shift, NX_DEVICERSHIFTKEYMASK, NX_DEVICELSHIFTKEYMASK)
    case 59: sides = (.control, NX_DEVICELCTLKEYMASK, NX_DEVICERCTLKEYMASK)
    case 62: sides = (.control, NX_DEVICERCTLKEYMASK, NX_DEVICELCTLKEYMASK)
    case 55: sides = (.command, NX_DEVICELCMDKEYMASK, NX_DEVICERCMDKEYMASK)
    case 54: sides = (.command, NX_DEVICERCMDKEYMASK, NX_DEVICELCMDKEYMASK)
    case 58: sides = (.option, NX_DEVICELALTKEYMASK, NX_DEVICERALTKEYMASK)
    case 61: sides = (.option, NX_DEVICERALTKEYMASK, NX_DEVICELALTKEYMASK)
    default: return false
    }
    let raw = flags.rawValue
    if raw & UInt(sides.own | sides.other) == 0 { return flags.contains(sides.flag) }
    return raw & UInt(sides.own) != 0
  }
  private static func isText(_ typed: String) -> Bool {
    // Function keys arrive in a private range.
    typed.unicodeScalars.first.map { $0.value >= 0x20 && !(0xf700...0xf8ff).contains($0.value) }
      ?? false
  }
  private static let special: [UInt16: UInt32] = {
    typealias Keys = KeyboardInputHandler
    var keys: [UInt16: UInt32] = [
      36: Keys.keysymReturn, 76: Keys.keysymReturn, 48: Keys.keysymTab,
      51: Keys.keysymBackspace, 117: Keys.keysymDelete, 53: Keys.keysymEscape,
      123: Keys.keysymLeft, 124: Keys.keysymRight, 125: Keys.keysymDown, 126: Keys.keysymUp,
      115: Keys.keysymHome, 119: Keys.keysymEnd, 116: Keys.keysymPageUp,
      121: Keys.keysymPageDown,
    ]
    for (index, code) in [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111].enumerated() {
      keys[UInt16(code)] = Keys.keysymF1 + UInt32(index)
    }
    return keys
  }()
}
