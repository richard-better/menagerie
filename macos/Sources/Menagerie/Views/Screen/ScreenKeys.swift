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
