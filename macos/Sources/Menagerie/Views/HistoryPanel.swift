import MenagerieCore
import SwiftUI

/// The checkout's recent history as a commit graph, with badges where origin,
/// your checkout and each machine sit. Commits the selected machine is missing
/// have amber dots.
struct HistoryPanel: View {
  var model: Model
  var body: some View {
    Group {
      if model.fleet?.repoPath == nil {
        ContentUnavailableView(
          "No Checkout", systemImage: "point.3.connected.trianglepath.dotted",
          description: Text("Add repo: to the fleet file to see its history here."))
      } else if let history = model.history, !history.commits.isEmpty {
        HistoryList(history: history, model: model)
      } else if let error = model.historyError {
        ContentUnavailableView(
          "Can’t Read the Checkout", systemImage: "exclamationmark.triangle",
          description: Text(error))
      } else if model.history != nil {
        ContentUnavailableView(
          "No Commits", systemImage: "point.3.connected.trianglepath.dotted",
          description: Text("The checkout has no commits yet."))
      } else {
        ProgressView("Loading History…").frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }
  }
}
