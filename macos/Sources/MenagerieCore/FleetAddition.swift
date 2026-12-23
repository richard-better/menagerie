import Foundation
import Yams

extension Tailnet.Peer {
  /// Edit only the machines mapping, retaining comments and the owner's formatting.
  func adding(to text: String, hostname: String) throws -> String {
    let fleet = try Fleet.parse(text)
    if configuredName(in: fleet) != nil { return text }
    let base = name.wholeMatch(of: /[a-zA-Z0-9][a-zA-Z0-9._-]*/) != nil ? name : "device"
    var key = base
    var number = 1
    while key.lowercased() == hostname.lowercased()
      || fleet.order.contains(where: {
        $0.caseInsensitiveCompare(key) == .orderedSame
      })
    {
      number += 1
      key = "\(base)-\(number)"
    }
    let encoded = String(decoding: try JSONEncoder().encode(id), as: UTF8.self)
    let ssh = device == .phone || device == .box ? "" : ", ssh: '\(address)'"
    let entry = "'\(key)': { device: \(device.rawValue), tailscale: \(encoded)\(ssh) }"
    let unsupported = FleetError(
      "Couldn’t safely update this YAML layout. Edit the fleet file to add this device.")
    guard let root = try compose(yaml: text)?.mapping else { throw unsupported }
    // Lines keep their own carriage returns, as a file may have some of each.
    let ending = text.contains("\r\n") ? "\r" : ""
    var lines = text.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false)
      .map { String($0) }
    if let machines = root["machines"]?.mapping, let mark = machines.mark,
      lines.indices.contains(mark.line - 1),
      lines[mark.line - 1].unicodeScalars.dropFirst(mark.column - 1).first == "{"
    {
      var line = lines[mark.line - 1]
      guard
        let start = line.unicodeScalars.index(
          line.startIndex, offsetBy: mark.column - 1, limitedBy: line.endIndex),
        start < line.endIndex, line[start] == "{"
      else { throw unsupported }
      line.insert(contentsOf: entry + (machines.isEmpty ? "" : ", "), at: line.index(after: start))
      lines[mark.line - 1] = line
    } else {
      let fields = Array(root)
      let index = fields.firstIndex { $0.key.string == "machines" }
      let next = index.flatMap { fields.dropFirst($0 + 1).first?.key.mark?.line }
      let end = next.map { $0 - 1 } ?? lines.firstIndex { $0.hasPrefix("...") } ?? lines.count
      let indent = root["machines"]?.mapping?.first?.key.mark?.column ?? 3
      let prefix = index == nil ? "machines:" + ending + "\n" : ""
      let addition = prefix + String(repeating: " ", count: indent - 1) + entry
      guard end <= lines.count else { throw unsupported }
      if end == lines.count && lines.last == "" {
        lines.insert(addition + ending, at: end - 1)
      } else {
        lines.insert(end == lines.count ? addition : addition + ending, at: end)
      }
    }
    let updated = lines.joined(separator: "\n")
    var parsed = try Fleet.parse(updated)
    guard parsed.machines.removeValue(forKey: key)?.tailscale == id else { throw unsupported }
    parsed.order.removeAll { $0 == key }
    guard parsed == fleet else { throw unsupported }
    return updated
  }

  public func add(to path: String, hostname: String = Deployment.hostname) throws {
    let original = URL(fileURLWithPath: path)
    let manager = FileManager.default
    let exists = manager.fileExists(atPath: path)
    let url = exists ? original.resolvingSymlinksInPath() : original
    let source =
      exists ? try String(contentsOf: url, encoding: .utf8) : Fleet.starter(hostname: hostname)
    let updated = try adding(to: source, hostname: hostname)
    guard updated != source else { return }
    try manager.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    if exists {
      guard try Data(contentsOf: url) == Data(source.utf8) else {
        throw FleetError("The fleet file changed. Try adding this machine again.")
      }
      try updated.write(to: url, atomically: true, encoding: .utf8)
    } else {
      try Data(updated.utf8).write(to: url, options: .withoutOverwriting)
    }
  }
}
