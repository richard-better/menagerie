import Foundation

enum ExplorerTab: String, CaseIterable {
  case generations, store, builds, inputs, options, preview

  var title: String {
    self == .preview ? "Sync Preview" : rawValue.capitalized
  }
}

extension Model {
  var explorerTabs: [ExplorerTab] {
    let hasProfile = nixProfile != nil
    let hasCheckout = fleet?.repoPath != nil
    return ExplorerTab.allCases.filter { tab in
      switch tab {
      case .generations, .store: hasProfile
      case .builds: true
      case .inputs: hasCheckout
      case .options, .preview: hasProfile && hasCheckout
      }
    }
  }

  private var explorerKey: String { "nixExplorer.\(fleetPath)/\(selected)" }

  var explorerTab: ExplorerTab {
    get {
      let tabs = explorerTabs
      if let tab = selectedTab, tabs.contains(tab) { return tab }
      return tabs.first ?? .builds
    }
    set {
      guard explorerTabs.contains(newValue) else { return }
      selectedTab = newValue
      explorerDefaults.set(newValue.rawValue, forKey: explorerKey)
    }
  }

  func explore(_ destination: ExplorerTab? = nil) {
    if case .explorer = focus {
      if let destination { explorerTab = destination }
      return
    }
    selectedTab = explorerDefaults.string(forKey: explorerKey).flatMap(ExplorerTab.init)
    if let destination { explorerTab = destination }
    focus = .explorer(returnTo: focus)
  }
}
