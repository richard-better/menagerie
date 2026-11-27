import SwiftUI

/// The fleet window's trailing inspector: the selected machine's sync log or the
/// commits it is missing, switched with a segmented control.
struct InspectorView: View {
  @Bindable var model: Model
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Picker("Panel", selection: $model.inspector) {
        ForEach(InspectorPanel.allCases) { panel in
          Text(panel.title).tag(Optional(panel))
        }
      }.pickerStyle(.segmented).labelsHidden()
      switch model.inspector {
      case .changes: MissingChangesView(text: model.missingChanges(model.selected))
      case .log, nil: JobLogView(job: model.jobs[model.selected])
      }
    }
    .padding(16)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .inspectorColumnWidth(min: 300, ideal: 380, max: 640)
  }
}
