import SwiftUI

struct MeshExitRow: View {
  let title: String
  var symbol: String?
  var flag: String?
  var subtitle: String?
  var detail = ""
  var checked = false
  var pushes = false
  let action: () -> Void
  @State private var hovered = false

  var body: some View {
    Button(action: action) {
      HStack(spacing: 10) {
        ZStack {
          if let flag {
            Text(flag).font(.system(size: 32)).fixedSize().frame(width: 18, height: 18).clipShape(
              Circle())
          } else if let symbol {
            Image(systemName: symbol).font(.system(size: 16))
          }
        }.frame(width: 20).accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
          Text(title)
          if let subtitle { Text(subtitle).font(.callout).foregroundStyle(.secondary) }
        }
        Spacer(minLength: 0)
        if !detail.isEmpty { Text(detail).font(.callout).foregroundStyle(.secondary) }
        if checked {
          Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Palette.accent)
        }
        if pushes { Image(systemName: "chevron.right").font(.callout).foregroundStyle(.secondary) }
      }
      .padding(.horizontal, 10).frame(minHeight: subtitle == nil ? 38 : 52)
      .background(
        checked ? Palette.selection : hovered ? Color.primary.opacity(0.07) : .clear,
        in: .rect(cornerRadius: 9)
      )
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(checked ? .isSelected : [])
    .onHover { hovered = $0 }
  }
}
