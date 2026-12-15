import Foundation

struct StoreInfo: Decodable {
  let deriver: String?
  let path: String?
  let narSize: Int64
  let references: [String]

  static func decode(_ data: Data) throws -> [String: StoreInfo] {
    let decoder = JSONDecoder()
    let graph: [String: StoreInfo]
    if data.first == UInt8(ascii: "[") {
      // Older versions include the path in each record.
      var records = [String: StoreInfo]()
      for info in try decoder.decode([StoreInfo].self, from: data) {
        guard let path = info.path else { throw FleetError("Missing Nix store path.") }
        records[path] = info
      }
      graph = records
    } else {
      graph = try decoder.decode([String: StoreInfo].self, from: data)
    }
    return graph
  }
}
