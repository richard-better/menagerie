import MenagerieCore
import SwiftUI

struct InputGraph: View {
  let graph: FlakeGraph
  @State private var trail = [String]()
  var body: some View {
    let key = trail.last ?? graph.root
    let links = graph.links[key] ?? []
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Button("Back", systemImage: "chevron.left") { trail.removeLast() }.disabled(trail.isEmpty)
          .labelStyle(.iconOnly).buttonStyle(.glass).buttonBorderShape(.circle)
        Text((["flake.lock"] + trail).joined(separator: " › ")).font(Metrics.heading).lineLimit(1)
          .truncationMode(.middle)
        Spacer()
        let count = links.count == 1 ? "1 input" : "\(links.count) inputs"
        Text(key == graph.root ? "\(count) · \(graph.links.count) nodes in lock file" : count)
          .foregroundStyle(Palette.muted)
      }
      HStack(alignment: .top, spacing: 20) {
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(links) { edge in
              HStack {
                BranchLink(last: edge.id == links.last?.id)
                Button {
                  open(edge.target)
                } label: {
                  HStack {
                    Text(edge.id)
                    if let follows = edge.follows {
                      Text("↪ " + follows).foregroundStyle(Palette.accent)
                    }
                    Spacer()
                    Text(pin(edge.target)).font(.callout.monospaced()).foregroundStyle(
                      Palette.muted)
                    Image(systemName: "chevron.right").font(.caption)
                  }.contentShape(.rect)
                }.buttonStyle(InspectorRowStyle())
              }.frame(height: 34)
            }
            if links.isEmpty { Text("No further inputs").foregroundStyle(Palette.muted) }
          }
        }.id(key)
        ScrollView {
          VStack(alignment: .leading, spacing: 12) {
            if let pin = graph.pins[key] {
              Text(pin.hasPrefix("sha256-") ? "Content hash" : "Locked revision").font(.headline)
              HStack {
                Text(pin.prefix(14)).font(.callout.monospaced()).lineLimit(1).help(pin)
                Button("Copy full pin", systemImage: "doc.on.doc") {
                  NSPasteboard.general.clearContents()
                  NSPasteboard.general.setString(pin, forType: .string)
                }.labelStyle(.iconOnly).buttonStyle(.plain).help("Copy " + pin)
              }
              if let date = graph.modified[key] {
                Text("Modified \(date.formatted(date:.abbreviated,time:.omitted))").foregroundStyle(
                  Palette.muted)
              }
              Text("Used by").font(.headline)
              ForEach(
                graph.links.keys.sorted().filter {
                  graph.links[$0]?.contains { $0.target == key } == true
                }, id: \.self
              ) { parent in
                Button(parent == graph.root ? "flake.lock" : parent) { open(parent) }.buttonStyle(
                  .link)
              }
              Divider()
            }
            Text("Nixpkgs pins").font(.headline)
            ForEach(graph.nixpkgs, id: \.self) { node in
              Button {
                open(node)
              } label: {
                VStack(alignment: .leading, spacing: 3) {
                  Text(node)
                  Text(pin(node)).font(.caption.monospaced()).foregroundStyle(Palette.muted)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 5)
              }.buttonStyle(InspectorRowStyle(selected: key == node))
            }
          }.frame(maxWidth: .infinity, alignment: .leading).padding(16)
        }.id(key).frame(width: 248).background(
          Palette.raised.opacity(0.7), in: .rect(cornerRadius: 16))
      }
    }
  }
  private func pin(_ key: String) -> String {
    String((graph.pins[key] ?? "").replacingOccurrences(of: "sha256-", with: "").prefix(10))
  }
  private func open(_ key: String) {
    if key == graph.root {
      trail = []
    } else if let i = trail.firstIndex(of: key) {
      trail = Array(trail.prefix(i + 1))
    } else {
      trail.append(key)
    }
  }
}
