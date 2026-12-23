import SwiftUI

/// A choice on a machine's page, as wide as a reading there and lined up with
/// it. Outside a form, macOS would centre the labels.
struct ChoiceRowStyle: LabeledContentStyle {
  func makeBody(configuration: Configuration) -> some View {
    HStack(spacing: 10) {
      configuration.label.foregroundStyle(Palette.ink)
      Spacer(minLength: 8)
      configuration.content
    }
    .font(.callout).frame(maxWidth: 312)
  }
}
