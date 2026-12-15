import MenagerieCore
import SwiftUI

struct ClosureList: View {
  let comparison: NixComparison
  let from: UInt64
  let to: UInt64
  enum Mode { case packages, paths, inventory }
  @Binding var mode: Mode
  @State private var package: String?
  @State private var query = ""
  @State private var expanded: String?

  var body: some View {
    let all = mode == .inventory || from == to
    let entries = comparison.entries.filter {
      (all ? $0.change != .removed : $0.change != .shared)
        && (query.isEmpty || $0.id.localizedCaseInsensitiveContains(query))
    }
    let grouped = mode == .packages && !all
    let packages =
      grouped
      ? comparison.packages.filter { change in
        query.isEmpty
          || (change.old + change.new).contains { $0.id.localizedCaseInsensitiveContains(query) }
      } : []
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        if grouped {
          Text(packages.count == 1 ? "1 package" : "\(packages.count) packages").fontWeight(
            .semibold)
        }
        let noun = entries.count == 1 ? "path" : "paths"
        Text(all ? "\(entries.count) \(noun) in #\(to)" : "\(entries.count) changed \(noun)")
          .foregroundStyle(Palette.muted)
        Spacer()
        Text("Archive size").foregroundStyle(Palette.muted)
        if !all {
          Text(size(comparison.beforeSize)).foregroundStyle(Palette.muted)
          Image(systemName: "arrow.right").foregroundStyle(Palette.muted)
        }
        Text(size(comparison.afterSize)).fontWeight(.semibold)
        if !all {
          let delta = comparison.afterSize - comparison.beforeSize
          Text((delta > 0 ? "+" : "") + size(delta))
            .foregroundStyle(Palette.muted)
        }
      }.monospacedDigit().help(
        "Full closure sizes in Nix archive format (NAR), not disk space reclaimed")
      Divider()
      if mode == .packages && !all && !entries.isEmpty {
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(packages) { change in
              Button {
                package = package == change.id ? nil : change.id
              } label: {
                HStack {
                  Image(systemName: package == change.id ? "chevron.down" : "chevron.right")
                    .font(.caption).frame(width: 12).foregroundStyle(Palette.muted)
                  Text(change.id).fontWeight(.medium).layoutPriority(1).lineLimit(1).truncationMode(
                    .middle)
                  Spacer()
                  Text(change.label).lineLimit(1).frame(maxWidth: 370, alignment: .trailing)
                    .truncationMode(.middle).help(change.label)
                    .foregroundStyle(Palette.muted)
                  HStack(spacing: 4) {
                    if change.delta != 0 {
                      Image(systemName: change.delta > 0 ? "arrow.up.right" : "arrow.down.right")
                        .font(.caption.weight(.medium)).foregroundStyle(Palette.muted)
                        .accessibilityHidden(true)
                    }
                    Text((change.delta > 0 ? "+" : "") + size(change.delta)).monospacedDigit()
                  }.frame(width: 108, alignment: .trailing)
                }.padding(.vertical, 8).contentShape(.rect)
              }.buttonStyle(InspectorRowStyle(selected: package == change.id))
              if package == change.id {
                ForEach(change.old + change.new) { entry in
                  row(entry, all: false).padding(.leading, 18)
                }
              }
            }
          }
        }
      } else if entries.isEmpty {
        ContentUnavailableView(
          grouped
            ? (query.isEmpty ? "No Package Changes" : "No Matching Packages")
            : (query.isEmpty ? "Identical Store Paths" : "No Matching Paths"),
          systemImage: "shippingbox")
      } else {
        ScrollView {
          LazyVStack(spacing: 0) {
            ForEach(entries) { entry in
              row(entry, all: all)
            }
          }
        }.id(all)
      }
    }.searchable(
      text: $query, placement: .toolbar, prompt: grouped ? "Filter packages" : "Filter store paths")
  }

  private func row(_ entry: NixComparison.Entry, all: Bool) -> some View {
    let open = expanded == entry.id
    return VStack(alignment: .leading, spacing: 0) {
      Button {
        expanded = open ? nil : entry.id
      } label: {
        HStack(spacing: 9) {
          Image(systemName: open ? "chevron.down" : "chevron.right")
            .font(.caption).frame(width: 12).foregroundStyle(Palette.muted)
          if !all {
            Image(systemName: entry.change == .added ? "plus" : "minus")
              .accessibilityLabel(entry.change == .added ? "Added" : "Removed")
          }
          Text(entry.name).lineLimit(1).truncationMode(.middle)
          Text(entry.id.dropFirst("/nix/store/".count).prefix(7)).font(.caption.monospaced())
            .foregroundStyle(
              Palette.muted)
          Spacer()
          Text(size(entry.size)).monospacedDigit().foregroundStyle(Palette.muted)
        }.padding(.vertical, 7).contentShape(.rect)
      }.buttonStyle(InspectorRowStyle(selected: open)).help("Why is this here?\n" + entry.id)
      if open {
        VStack(alignment: .leading, spacing: 6) {
          DependencyGraph(comparison: comparison, entry: entry)
          Divider().padding(.vertical, 4)
          Text("Reference path in #\(entry.change == .removed ? from : to)").fontWeight(.semibold)
          ForEach(comparison.chain(to: entry), id: \.self) { path in
            HStack(spacing: 8) {
              Image(systemName: path == entry.id ? "shippingbox" : "arrow.down")
                .frame(width: 16)
              Text(NixComparison.Entry.name(of: path)).font(.callout.monospaced())
                .textSelection(.enabled)
            }
            .foregroundStyle(path == entry.id ? Palette.ink : Palette.muted)
            .help(path)
            .contextMenu {
              Button("Copy Store Path") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(path, forType: .string)
              }
            }
          }
        }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
          .background(Palette.raised, in: .rect(cornerRadius: Metrics.cornerRadius))
      }
    }
  }

  private func size(_ bytes: Int64) -> String {
    bytes == 0 ? "0 B" : bytes.formatted(.byteCount(style: .binary))
  }
}
