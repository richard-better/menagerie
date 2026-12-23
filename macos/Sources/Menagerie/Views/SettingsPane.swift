import SwiftUI

/// The pages of Settings, in the order its sidebar lists them.
enum SettingsPane: String, CaseIterable, Identifiable {
  case fleet, agent, iPhones, plugins, terminal
  var id: Self { self }
  var title: String {
    switch self {
    case .fleet: "Fleet"
    case .agent: "This Mac"
    case .iPhones: "iPhones"
    case .plugins: "Plugins"
    case .terminal: "Terminal"
    }
  }
  var icon: String {
    switch self {
    case .fleet: "square.stack.3d.up"
    case .agent: "desktopcomputer"
    case .iPhones: "iphone"
    case .plugins: "puzzlepiece.extension"
    case .terminal: "terminal"
    }
  }
}
