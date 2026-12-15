import MenagerieCore
import SwiftUI

struct OptionsPanel: View {
  let commit: String
  let options: [NixEvaluation.Option]
  @State private var query = ""
  @State private var selected: String?
  var body: some View {
    let matches = options.filter { query.isEmpty || $0.id.localizedCaseInsensitiveContains(query) }
    let option = matches.first { $0.id == selected } ?? matches.first
    HStack(spacing: 16) {
      VStack(spacing: 8) {
        HStack {
          Text(matches.count == 1 ? "1 option" : "\(matches.count) options").font(Metrics.heading)
          Spacer()
          Text("Checkout \(commit.prefix(8))").foregroundStyle(Palette.muted)
        }.padding(.horizontal, 8)
        if matches.isEmpty {
          ContentUnavailableView.search(text: query)
        } else {
          List(matches, selection: Binding(get: { option?.id }, set: { selected = $0 })) { item in
            HStack {
              Text(item.id).lineLimit(1).truncationMode(.middle).help(item.id)
              Spacer()
              value(item.value).lineLimit(1)
            }.padding(.vertical, 4).contentShape(.rect)
              .contextMenu { copyName(item.id) }
          }.listStyle(.inset).scrollContentBackground(.hidden)
        }
      }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
      if let option {
        ScrollView {
          VStack(alignment: .leading, spacing: 16) {
            HStack {
              Image(systemName: "switch.2").font(.title2).foregroundStyle(Palette.accent)
              Spacer()
              copyName(option.id).labelStyle(.iconOnly).buttonStyle(.borderless).help(
                "Copy option name")
            }
            Text(option.id).font(.title3.weight(.semibold)).textSelection(.enabled)
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
              GridRow {
                Text("Value").foregroundStyle(Palette.muted)
                value(option.value).textSelection(.enabled)
              }
              GridRow {
                Text("Type").foregroundStyle(Palette.muted)
                Text(option.type).textSelection(.enabled)
              }
            }
            if !option.files.isEmpty || !option.declarations.isEmpty { Divider() }
            sources("Defined in", option.files)
            if Set(option.declarations) != Set(option.files) {
              sources("Declared in", option.declarations)
            }
          }.frame(maxWidth: .infinity, alignment: .leading).padding(18)
        }.id(option.id).frame(width: 254)
          .background(Palette.raised.opacity(0.7), in: .rect(cornerRadius: 16))
      }
    }.searchable(text: $query, placement: .toolbar, prompt: "Filter options")
  }

  private func copyName(_ name: String) -> some View {
    Button("Copy Option Name", systemImage: "doc.on.doc") {
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString(name, forType: .string)
    }
  }

  @ViewBuilder private func value(_ text: String) -> some View {
    if text == "true" || text == "false" {
      Label(text, systemImage: text == "true" ? "checkmark.circle.fill" : "minus.circle")
        .foregroundStyle(text == "true" ? Palette.accent : Palette.muted)
    } else {
      Text(text).foregroundStyle(Palette.muted).lineLimit(1).truncationMode(.middle).help(text)
    }
  }

  @ViewBuilder private func sources(_ title: String, _ paths: [String]) -> some View {
    if !paths.isEmpty {
      Text(title).font(.headline)
      ForEach(Set(paths).sorted(), id: \.self) { file in
        let source = URL(fileURLWithPath: file).resolvingSymlinksInPath()
        if source.path == file, file.hasPrefix("/nix/store/"), file.hasSuffix(".nix"),
          !Commit.looksSecret(file), FileManager.default.fileExists(atPath: file)
        {
          Button {
            NSWorkspace.shared.open(source)
          } label: {
            Label(
              file.split(separator: "/").dropFirst(3).joined(separator: "/"),
              systemImage: "arrow.up.right.square")
          }.buttonStyle(.link).foregroundStyle(Palette.accent).help(file)
        } else {
          Text(file == "<unknown-file>" ? "Source unavailable" : file).foregroundStyle(
            Palette.muted
          ).textSelection(.enabled)
        }
      }
    }
  }
}
