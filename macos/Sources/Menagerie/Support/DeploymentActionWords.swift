import MenagerieCore

extension Deployment.Action {
  /// "Sync", "Roll Back" or "Switch": the action as a title.
  var title: String {
    switch self {
    case .sync: "Sync"
    case .rollback: "Roll Back"
    case .build: "Switch"
    }
  }
  /// "sync", "rollback" or "switch", for sentences.
  var noun: String {
    switch self {
    case .sync: "sync"
    case .rollback: "rollback"
    case .build: "switch"
    }
  }
  /// "Syncing", "Rolling Back" or "Switching", while it runs.
  var running: String {
    switch self {
    case .sync: "Syncing"
    case .rollback: "Rolling Back"
    case .build: "Switching"
    }
  }
  /// "Synced", "Rolled back" or "Switched", once it succeeds.
  var done: String {
    switch self {
    case .sync: "Synced"
    case .rollback: "Rolled back"
    case .build: "Switched"
    }
  }
}
