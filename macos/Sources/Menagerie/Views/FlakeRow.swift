import MenagerieCore
import SwiftUI

struct FlakeRow: View {
  let input: FlakeLock.Input
  let image: NSImage?
  let check: FlakeCheck?
  let failure: String?
  @Binding var selection: Set<String>
  let update: () -> Void

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 12) {
        Toggle(input.id, isOn: $selection[contains: input.id]).labelsHidden().toggleStyle(.checkbox)
          .disabled(!input.canUpdate).opacity(input.canUpdate ? 1 : 0).frame(width: 20)
        HStack(spacing: 10) {
          avatar
          VStack(alignment: .leading, spacing: 3) {
            Text(input.id).font(.body.weight(.semibold))
            Text(input.ref.flatMap { input.pinned ? nil : $0 } ?? input.source).font(.callout)
              .foregroundStyle(Palette.muted)
          }.truncationMode(.middle)
        }.frame(maxWidth: .infinity, alignment: .leading).help(input.source)
        VStack(alignment: .leading, spacing: 3) {
          Text(input.follows ? "Shared" : input.version).monospaced().help(
            input.revision ?? input.version)
          if let date = input.date {
            Text(date.formatted(.dateTime.month(.abbreviated).day().year())).font(.callout)
              .foregroundStyle(Palette.muted)
          }
        }.frame(width: 106, alignment: .leading)
        ZStack(alignment: .trailing) { status }.frame(width: 132, alignment: .trailing)
        Group {
          if input.canUpdate && !(check?.head == input.revision && check != nil) {
            Button("Update…", action: update).buttonStyle(.glass).buttonBorderShape(.capsule)
              .controlSize(.small).help("Review changes to \(input.id)")
          } else if input.pinned {
            Label("Pinned", systemImage: "pin").font(.callout).foregroundStyle(Palette.muted)
          } else {
            Color.clear.frame(height: 1)
          }
        }.frame(width: 86)
      }.lineLimit(1).padding(.vertical, 11)
      Divider().padding(.leading, 32)
    }
  }

  private var avatar: some View {
    ZStack {
      RoundedRectangle(cornerRadius: 8).fill(Palette.raised)
      if let image {
        Image(nsImage: image).resizable().scaledToFit().background(Palette.panel)
      } else {
        Text(String((input.owner ?? input.id).prefix(2)).uppercased()).font(.callout.bold())
      }
    }.frame(width: 34, height: 34).clipShape(.rect(cornerRadius: 8)).accessibilityHidden(true)
  }

  @ViewBuilder private var status: some View {
    if let check, let link = input.compare(to: check.head) {
      if check.head == input.revision {
        Image(systemName: "checkmark").foregroundStyle(Palette.green).accessibilityLabel(
          "Up to date"
        ).help("Up to date")
      } else {
        Link(destination: link) {
          HStack(spacing: 4) {
            if check.diverged {
              Text("Diverged")
            } else if let count = check.ahead {
              Text(count == 1 ? "1 commit" : "\(count.formatted()) commits")
            } else {
              Text("Compare")
            }
            Image(systemName: "arrow.up.right").font(.caption.bold())
          }.foregroundStyle(Palette.amber)
        }.buttonStyle(.plain).help("Compare with \(check.head.prefix(8)) on GitHub")
      }
    } else if let failure {
      Image(systemName: "exclamationmark.triangle").foregroundStyle(Palette.amber).help(failure)
        .accessibilityLabel(failure)
    } else if input.canUpdate {
      Text(input.repository == nil || input.revision == nil ? "Via Nix" : "…").foregroundStyle(
        Palette.muted)
    }
  }
}
