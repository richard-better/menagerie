import SwiftUI

/// What is wrong with the fleet file, and why the last action did not start.
struct FleetNotes: View {
  var model: Model
  var body: some View {
    if let note = model.fleetProblemNote { line(note) }
    if let error = model.error {
      HStack(alignment: .firstTextBaseline) {
        line(error)
        Button("Dismiss", systemImage: "xmark") { model.error = nil }
          .labelStyle(.iconOnly).buttonStyle(.borderless).help("Dismiss")
      }
    }
  }
  private func line(_ text: String) -> some View {
    Label(text, systemImage: "exclamationmark.triangle").foregroundStyle(Palette.amber)
      .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
  }
}
