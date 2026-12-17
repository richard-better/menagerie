import SwiftUI

struct MeshRoutePicker: View {
  let mesh: MeshPreview
  let name: String
  let select: @MainActor (MeshPreview.Node, [String]) -> Void
  @State private var showing = false

  var body: some View {
    let selected = mesh.routes[name] ?? mesh.direct(name)
    Button {
      showing.toggle()
    } label: {
      HStack(spacing: 5) {
        Text(selected.title)
        Image(systemName: "chevron.down").font(.caption2.weight(.semibold))
      }
    }
    .buttonStyle(.bordered).buttonBorderShape(.capsule)
    .accessibilityLabel("Internet exit for \(name)").accessibilityValue(selected.title)
    .help("Preview a route for \(name)")
    .background {
      MeshExitAnchor(showing: $showing, mesh: mesh, name: name, select: select)
    }
    .onChange(of: name) { showing = false }
  }
}
