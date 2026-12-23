import Foundation

/// A page of Settings. Each plugin of this Mac's has one of its own.
enum SettingsPane: Hashable, Identifiable, RawRepresentable {
  case fleet, agent, iPhones, terminal, plugins
  case plugin(String)
  /// Those there always are, in the order the sidebar lists them.
  static let general: [SettingsPane] = [.fleet, .agent, .iPhones, .terminal]
  private static let names: [(SettingsPane, String)] = [
    (.fleet, "fleet"), (.agent, "agent"), (.iPhones, "iPhones"), (.terminal, "terminal"),
    (.plugins, "plugins"),
  ]
  private static let prefix = "plugin:"
  var id: Self { self }
  /// As the last page is remembered.
  var rawValue: String {
    if case .plugin(let id) = self { return Self.prefix + id }
    return Self.names.first { $0.0 == self }?.1 ?? ""
  }
  init?(rawValue: String) {
    if rawValue.hasPrefix(Self.prefix) {
      self = .plugin(String(rawValue.dropFirst(Self.prefix.count)))
    } else if let pane = Self.names.first(where: { $0.1 == rawValue }) {
      self = pane.0
    } else {
      return nil
    }
  }
  var title: String {
    switch self {
    case .fleet: "Fleet"
    case .agent: "This Mac"
    case .iPhones: "iPhones"
    case .terminal: "Terminal"
    case .plugins: "Overview"
    case .plugin(let id): id
    }
  }
  var icon: String {
    switch self {
    case .fleet: "square.stack.3d.up"
    case .agent: "desktopcomputer"
    case .iPhones: "iphone"
    case .terminal: "terminal"
    case .plugins: "square.grid.2x2"
    case .plugin: "puzzlepiece.extension"
    }
  }
}
