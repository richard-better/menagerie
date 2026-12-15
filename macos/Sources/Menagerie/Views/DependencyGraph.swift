import MenagerieCore
import SwiftUI

struct DependencyGraph: View {
  let comparison: NixComparison
  let entry: NixComparison.Entry
  @State private var trail = [String]()
  @State private var reverse = false

  var body: some View {
    let path = trail.last ?? entry.id
    let links = comparison.neighbors(of: path, reverse: reverse, older: entry.change == .removed)
    VStack(alignment: .leading, spacing: 6) {
      HStack {
        Button("Back", systemImage: "chevron.left") { trail.removeLast() }
          .disabled(trail.isEmpty).labelStyle(.iconOnly).buttonStyle(.glass).buttonBorderShape(
            .circle)
        Text(NixComparison.Entry.name(of: path)).lineLimit(1).truncationMode(.middle).help(path)
        Spacer()
        Picker("Direction", selection: $reverse) {
          Text("Uses").tag(false)
          Text("Used by").tag(true)
        }.pickerStyle(.segmented).labelsHidden().controlSize(.large).fixedSize()
      }
      if links.isEmpty {
        Text(
          reverse ? "Nothing in this generation uses this path" : "This path has no dependencies"
        ).foregroundStyle(
          Palette.muted)
      }
      VStack(spacing: 0) {
        ForEach(links, id: \.self) { link in
          HStack {
            BranchLink(last: link == links.last)
            Button {
              if let i = trail.firstIndex(of: link) {
                trail = Array(trail.prefix(i + 1))
              } else if link == entry.id {
                trail = []
              } else {
                trail.append(link)
              }
            } label: {
              HStack {
                Text(NixComparison.Entry.name(of: link)).lineLimit(1).truncationMode(.middle)
                Text(link.dropFirst(11).prefix(7)).font(.caption.monospaced()).foregroundStyle(
                  Palette.muted)
                Spacer()
                Image(systemName: "chevron.right").font(.caption)
              }.contentShape(.rect)
            }.buttonStyle(InspectorRowStyle()).help(link)
          }.frame(height: 32)
        }
      }
    }
  }
}
