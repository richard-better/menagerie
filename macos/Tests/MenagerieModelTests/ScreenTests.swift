import AppKit
import FleetKit
import ScreenKit
import Testing

@testable import Menagerie

private typealias Keys = KeyboardInputHandler

@Test func aMacMakesItsOwnCharactersOfOption() {
  let e = ScreenKeys(code: 14, typed: "é", base: "e", flags: .option, apple: true)
  #expect(e?.key == 0x65)
  #expect(e?.alt == nil)
  #expect(ScreenKeys.modifier(58, apple: true) == Keys.keysymMetaL)
}
@Test func elsewhereOptionTypesWhatItTypesHere() {
  let bracket = ScreenKeys(code: 3, typed: "[", base: "f", flags: .option, apple: false)
  #expect(bracket?.key == 0x5b)
  #expect(bracket?.alt == nil)
  // An arrow, or a key Option makes nothing of, is pressed with Alt.
  let left = ScreenKeys(
    code: 123, typed: "\u{f702}", base: "\u{f702}", flags: .option, apple: false)
  #expect(left?.key == Keys.keysymLeft)
  #expect(left?.alt == Keys.keysymAltL)
  #expect(ScreenKeys.modifier(58, apple: false) == nil)
}
@Test func aShortcutSendsItsLetterNotAControlCharacter() {
  let copy = ScreenKeys(code: 8, typed: "\u{3}", base: "c", flags: .control, apple: false)
  #expect(copy?.key == 0x63)
  let typed = ScreenKeys(code: 0, typed: "Á", base: "Á", flags: .shift, apple: true)
  #expect(typed?.key == 0xc1)
  #expect(ScreenKeys(code: 200, typed: "", base: "", flags: [], apple: true) == nil)
}
@Test func aPointOnThePictureIsAPixelThere() throws {
  let fit = try #require(
    ScreenFit(
      size: CGSize(width: 1280, height: 800), in: CGRect(x: 0, y: 0, width: 640, height: 600)))
  #expect(fit.frame == CGRect(x: 0, y: 100, width: 640, height: 400))
  #expect(fit.pixel(at: CGPoint(x: 320, y: 300)) == (640, 400))
  #expect(fit.pixel(at: CGPoint(x: -5, y: 900)) == (0, 799))
  #expect(ScreenFit(size: .zero, in: fit.frame) == nil)
}
@Test func aModifierIsHeldByItsOwnSide() {
  func flags(_ generic: NSEvent.ModifierFlags, _ side: Int32) -> NSEvent.ModifierFlags {
    NSEvent.ModifierFlags(rawValue: generic.rawValue | UInt(side))
  }
  let left = flags(.control, NX_DEVICELCTLKEYMASK)
  #expect(ScreenKeys.isHeld(59, flags: left))
  // Letting go of the right one while the left is still down.
  #expect(!ScreenKeys.isHeld(62, flags: left))
  #expect(!ScreenKeys.isHeld(59, flags: []))
  #expect(ScreenKeys.isHeld(55, flags: .command))
}
@MainActor @Test func closingTheWindowEndsTheScreen() {
  let model = Model()
  let address = ScreenAddress(host: "127.0.0.1", port: 1, user: nil)
  model.screen = ScreenConnection(machine: "studio", address: address)
  model.focus = .screen
  model.closeWindow()
  #expect(model.focus == nil)
  #expect(model.screen == nil)
}
