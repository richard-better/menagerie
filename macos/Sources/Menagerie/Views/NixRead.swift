import MenagerieCore
import SwiftUI

struct NixRead<Value: Sendable, Content: View>: View {
  let title: String
  let failureTitle: String
  let read: @Sendable (Cancellation) throws -> Value
  @ViewBuilder let content: (Value) -> Content
  @State private var result: Value?
  @State private var failure: String?
  @State private var reload = UUID()

  var body: some View {
    Group {
      if let result {
        content(result)
          .toolbar {
            ToolbarItem(placement: .primaryAction) {
              Button("Refresh", systemImage: "arrow.clockwise") { reload = UUID() }
            }
          }
      } else if let failure {
        ContentUnavailableView {
          Label(failureTitle, systemImage: "exclamationmark.triangle")
        } description: {
          ScrollView { Text(failure).textSelection(.enabled) }.frame(maxHeight: 180)
        } actions: {
          Button("Try Again") { reload = UUID() }
        }
      } else {
        ProgressView(title + "…").frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }.task(id: reload) {
      result = nil
      failure = nil
      let cancel = Cancellation()
      await withTaskCancellationHandler {
        do {
          let value = try await Task.detached(priority: .userInitiated) { [read] in try read(cancel)
          }.value
          if !Task.isCancelled { result = value }
        } catch {
          if !Task.isCancelled { failure = String(String(describing: error).suffix(2000)) }
        }
      } onCancel: {
        cancel.cancel()
      }
    }
  }
}
