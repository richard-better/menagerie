import CryptoKit
import Foundation

/// Data sealed with a key both sides hold, so that whoever carries it can
/// neither read nor change it, nor pass it off as made for something else.
/// The agent seals the same way: ChaCha20-Poly1305, its nonce in front.
public enum Sealed {
  public static func newKey() -> [UInt8] {
    SymmetricKey(size: .bits256).withUnsafeBytes { Array($0) }
  }
  public static func seal(_ data: Data, key: [UInt8], purpose: String) throws -> Data {
    try ChaChaPoly.seal(
      data, using: SymmetricKey(data: key), authenticating: Data(purpose.utf8)
    ).combined
  }
  public static func open(_ data: Data, key: [UInt8], purpose: String) throws -> Data {
    try ChaChaPoly.open(
      ChaChaPoly.SealedBox(combined: data), using: SymmetricKey(data: key),
      authenticating: Data(purpose.utf8))
  }
}
