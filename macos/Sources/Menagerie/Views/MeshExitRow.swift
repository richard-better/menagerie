import SwiftUI

struct MeshExitRow: View {
  typealias Node = MeshPreview.Node
  let node: Node
  static let height: CGFloat = 37
  let selected: Bool
  let showsCityMenu: Bool
  let focused: Bool
  var detail: String = ""
  let choose: @MainActor (Node) -> Void
  @State private var hovered = false

  private static let flags: [MeshPreview.Country: NSImage] = {
    var images: [MeshPreview.Country: NSImage] = [:]
    for country in MeshPreview.Country.allCases {
      if let url = Bundle.main.url(
        forResource: country.locations.flag, withExtension: "svg", subdirectory: "flags")
      {
        images[country] = NSImage(contentsOf: url)
      }
    }
    return images
  }()

  var body: some View {
    HStack(spacing: 0) {
      Button {
        choose(node)
      } label: {
        HStack(spacing: 10) {
          if let country = node.country, let flag = Self.flags[country] {
            Image(nsImage: flag).resizable().frame(width: 19, height: 19).clipShape(Circle())
              .accessibilityHidden(true)
          } else {
            Image(systemName: node.country == nil ? "desktopcomputer" : "globe")
              .font(.system(size: 16)).frame(width: 19).accessibilityHidden(true)
          }
          Text(node.country?.rawValue ?? node.title).lineLimit(1)
          Spacer(minLength: 4)
          if !showsCityMenu, case .vpn(_, let city?) = node {
            Text(city).foregroundStyle(.secondary)
          }
          if focused { Image(systemName: "return").foregroundStyle(.secondary) }
          if !detail.isEmpty { Text(detail).foregroundStyle(.primary.opacity(0.78)).font(.callout) }
        }.frame(height: Self.height).contentShape(.rect)
      }.buttonStyle(.plain)
        .accessibilityValue(node.destination)
        .accessibilityAddTraits(selected ? .isSelected : [])
      if showsCityMenu, case .vpn(let country, _) = node {
        Picker("City", selection: Binding(get: { node }, set: { choose($0) })) {
          Text("Automatic").tag(Node.vpn(country))
          ForEach(country.locations.cities, id: \.self) { place in
            Text(place).tag(Node.vpn(country, city: place))
          }
        }.pickerStyle(.menu).labelsHidden().buttonBorderShape(.capsule).fixedSize()
          .accessibilityLabel("City in \(country.rawValue)").help(
            "Choose a city in \(country.rawValue)")
      }
    }
    .padding(.leading, 10).padding(.trailing, 6)
    .background(
      selected ? Palette.selection : hovered ? Color.primary.opacity(0.06) : .clear,
      in: .rect(cornerRadius: 9)
    )
    .overlay {
      if focused {
        RoundedRectangle(cornerRadius: 9).strokeBorder(Palette.tint, lineWidth: 1.5)
          .allowsHitTesting(false)
      }
    }
    .onHover { hovered = $0 }
  }
}
