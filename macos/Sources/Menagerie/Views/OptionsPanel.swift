import MenagerieCore
import SwiftUI

struct OptionsPanel: View {
  let commit: String
  let options: [NixEvaluation.Option]
  @State private var query = ""
  @State private var selected: String?
  var body: some View {
    let matches = options.filter { query.isEmpty || $0.id.localizedCaseInsensitiveContains(query) }
    VStack(spacing: 12) {
      HStack {
        Text("\(matches.count) options · Checkout \(commit.prefix(8))").foregroundStyle(
          Palette.muted)
        Spacer()
        TextField("Filter options", text: $query).textFieldStyle(.roundedBorder).frame(
          maxWidth: 240)
      }
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 0) {
          ForEach(matches) { option in
            let open = selected == option.id
            Button {
              selected = open ? nil : option.id
            } label: {
              HStack {
                Image(systemName: open ? "chevron.down" : "chevron.right").font(.caption).frame(
                  width: 12)
                Text(option.id).font(.body.monospaced()).lineLimit(open ? nil : 1).truncationMode(
                  .middle)
                Spacer()
                Text(option.value).foregroundStyle(Palette.muted)
              }.padding(.vertical, 7).contentShape(.rect)
            }.buttonStyle(.plain).help(option.id)
              .contextMenu {
                Button("Copy Option Name") {
                  NSPasteboard.general.clearContents()
                  NSPasteboard.general.setString(option.id, forType: .string)
                }
              }
            if open {
              VStack(alignment: .leading, spacing: 8) {
                Text("Type · \(option.type)").foregroundStyle(Palette.muted)
                sources("Defined in", option.files)
                if Set(option.declarations) != Set(option.files) {
                  sources("Declared in", option.declarations)
                }
              }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(
                Palette.raised, in: .rect(cornerRadius: 8))
            }
          }
        }
      }
    }
  }

  @ViewBuilder private func sources(_ title: String, _ paths: [String]) -> some View {
    if !paths.isEmpty {
      Text(title).font(.callout.weight(.semibold))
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
          Text(file == "<unknown-file>" ? "Source unavailable" : file).textSelection(.enabled)
        }
      }
    }
  }
}
