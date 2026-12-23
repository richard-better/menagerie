import SwiftUI

/// A sidebar's label with its icon in ink, since sage is for what is selected.
struct InkIconLabelStyle: LabelStyle {
  func makeBody(configuration: Configuration) -> some View {
    Label {
      configuration.title
    } icon: {
      // White on the selected row, as the title is.
      configuration.icon.foregroundStyle(.primary)
    }
  }
}
