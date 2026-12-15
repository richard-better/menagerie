import MenagerieCore
import SwiftUI

struct ClosureList: View {
  let comparison: NixComparison
  let from: UInt64
  let to: UInt64
  @State private var inventory = false
  @State private var query = ""
  @State private var expanded: String?

  var body: some View {
    let all = inventory || from == to
    let entries = comparison.entries.filter {
      (all ? $0.change != .removed : $0.change != .shared)
        && (query.isEmpty || $0.id.localizedCaseInsensitiveContains(query))
    }
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        if from != to {
          Picker("Show", selection: $inventory) {
            Text("Changes").tag(false)
            Text("All in #\(to)").tag(true)
          }.pickerStyle(.segmented).labelsHidden().fixedSize()
        }
        Spacer()
        TextField("Filter store paths", text: $query).textFieldStyle(.roundedBorder)
          .frame(maxWidth: 220)
      }
      HStack {
        Text(entries.count == 1 ? "1 path" : "\(entries.count) paths").foregroundStyle(
          Palette.muted)
        Spacer()
        if !all {
          Text(size(comparison.beforeSize)).foregroundStyle(Palette.muted)
          Image(systemName: "arrow.right").foregroundStyle(Palette.muted)
        }
        Text(size(comparison.afterSize)).fontWeight(.semibold)
        Text("NAR").foregroundStyle(Palette.muted)
        if !all {
          let delta = comparison.afterSize - comparison.beforeSize
          Text((delta > 0 ? "+" : "") + size(delta))
            .foregroundStyle(Palette.muted)
        }
      }.monospacedDigit().help("Full closure sizes in Nix archive format, not disk space reclaimed")
      Divider()
      if entries.isEmpty {
        ContentUnavailableView(
          query.isEmpty ? "Identical Store Paths" : "No Matching Paths", systemImage: "shippingbox")
      } else {
        ScrollView {
          LazyVStack(spacing: 0) {
            ForEach(entries) { entry in
              row(entry, all: all)
            }
          }
        }.id(all)
      }
    }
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
      }.buttonStyle(.plain).help(entry.id)
      if open {
        VStack(alignment: .leading, spacing: 6) {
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
    bytes.formatted(.byteCount(style: .binary))
  }
}
