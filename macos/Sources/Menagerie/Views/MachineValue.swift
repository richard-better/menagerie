import SwiftUI

/// A label and what belongs to it on a machine's page, one over the other, so
/// that it is clear whose the value is in columns side by side.
struct MachineValue<Content: View>: View {
  var label: String
  @ViewBuilder var content: Content
  var body: some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(label).font(.callout).foregroundStyle(Palette.muted)
      content
    }
    .lineLimit(1).truncationMode(.tail)
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}
