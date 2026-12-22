import FleetKit
import Foundation
import Security

/// The account a machine's screen was last signed in to with, in this device's
/// keychain alone: it is neither synced nor shared with other machines.
public struct ScreenCredentials: Codable, Equatable, Sendable {
  public var user: String
  public var password: String
  public init(user: String, password: String) {
    self.user = user
    self.password = password
  }

  private static func query(_ address: ScreenAddress) -> [CFString: Any] {
    [
      kSecClass: kSecClassGenericPassword,
      kSecAttrService: "me.richardb.menagerie.screen",
      kSecAttrAccount: "\(address.host):\(address.port)",
    ]
  }
  public static func saved(for address: ScreenAddress) -> Self? {
    var query = query(address)
    query[kSecReturnData] = true
    var item: CFTypeRef?
    guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
      let data = item as? Data
    else { return nil }
    return try? JSONDecoder().decode(Self.self, from: data)
  }
  @discardableResult public func save(for address: ScreenAddress) -> Bool {
    guard let data = try? JSONEncoder().encode(self) else { return false }
    Self.forget(address)
    var item = Self.query(address)
    item[kSecValueData] = data
    item[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
    return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
  }
  public static func forget(_ address: ScreenAddress) {
    SecItemDelete(query(address) as CFDictionary)
  }
}
