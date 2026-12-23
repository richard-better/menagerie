import Foundation

/// A page of Settings. Each plugin of this Mac's has one of its own.
enum SettingsPane: Hashable, Identifiable, RawRepresentable {
  case fleet, agent, iPhones, terminal, plugins
  case plugin(String)
  /// Those there always are, in the order the sidebar lists them.
  static let general: [SettingsPane] = [.fleet, .agent, .iPhones, .terminal]
  private static let prefix = "plugin:"
  var id: Self { self }
  /// As the last page is remembered. Swift compares pages by it, so it must not
  /// compare pages itself.
  var rawValue: String {
    switch self {
    case .fleet: "fleet"
    case .agent: "agent"
    case .iPhones: "iPhones"
    case .terminal: "terminal"
    case .plugins: "plugins"
    case .plugin(let id): Self.prefix + id
    }
  }
  init?(rawValue: String) {
    switch rawValue {
    case "fleet": self = .fleet
    case "agent": self = .agent
    case "iPhones": self = .iPhones
    case "terminal": self = .terminal
    case "plugins": self = .plugins
    case _ where rawValue.hasPrefix(Self.prefix):
      self = .plugin(String(rawValue.dropFirst(Self.prefix.count)))
    default: return nil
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
