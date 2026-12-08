import SwiftUI

/// The folder on show and the ones above it, back to the scanned disk; each
/// one above opens again.
struct DiskCrumbs: View {
  var root: String
  var path: [String]
  var open: ([String]) -> Void
  var body: some View {
    HStack(spacing: 4) {
      ForEach(0...path.count, id: \.self) { depth in
        if depth > 0 {
          Image(systemName: "chevron.compact.right").foregroundStyle(Palette.muted)
            .accessibilityHidden(true)
        }
        let name = depth == 0 ? root : path[depth - 1]
        if depth == path.count {
          Text(name).fontWeight(.semibold).lineLimit(1)
        } else {
          Button(name) { open(Array(path.prefix(depth))) }
            .buttonStyle(.borderless).foregroundStyle(Palette.accent).lineLimit(1)
            .help("Open \(name)")
        }
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel("Folder")
  }
}
