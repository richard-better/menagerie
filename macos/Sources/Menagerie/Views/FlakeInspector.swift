import MenagerieCore
import SwiftUI

extension FlakeCheck {
  var summary: String {
    if diverged { return "Diverged" }
    guard let ahead else { return "Update available" }
    return ahead == 1 ? "1 commit" : "\(ahead.formatted()) commits"
  }
}

struct FlakeInspector: View {
  let input: FlakeLock.Input
  let state: FlakeState
  @State private var subjects: [String]?
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 20) {
        VStack(alignment: .leading, spacing: 5) {
          Text(input.id).font(.title.bold())
          Text([input.source, input.ref].compactMap { $0 }.joined(separator: " · "))
            .foregroundStyle(Palette.muted)
        }
        if state.available(input), let check = state.checks[input.id],
          let url = input.compare(to: check.head)
        {
          HStack(spacing: 12) {
            Text(input.version).foregroundStyle(Palette.muted).help(input.revision ?? "")
            Image(systemName: "arrow.right").foregroundStyle(Palette.muted)
            Text(check.head.prefix(8)).help(check.head)
          }.font(.system(.body, design: .monospaced))
          HStack {
            Text(check.summary).fontWeight(.semibold)
            Spacer()
            Link("Compare on GitHub ↗", destination: url).foregroundStyle(Palette.muted)
          }
          VStack(alignment: .leading, spacing: 13) {
            if let subjects {
              ForEach(subjects.indices, id: \.self) { i in Text(verbatim: subjects[i]) }
              if subjects.isEmpty && check.ahead != 0 {
                Text("Commit details unavailable.").foregroundStyle(Palette.muted)
              } else if let count = check.ahead, count > subjects.count {
                Link("View all \(count.formatted()) commits on GitHub", destination: url)
              }
            } else {
              ProgressView().controlSize(.small)
            }
          }.task(id: url) {
            subjects = nil
            let lines = try? await check.subjects(for: input)
            if !Task.isCancelled { subjects = lines ?? [] }
          }
        } else if !input.follows {
          if let revision = input.revision {
            Text("Locked at \(revision.prefix(8))").monospaced().help(revision)
          }
          if input.pinned {
            Text("Pinned to \(input.version)")
          } else if let failure = state.failures[input.id] {
            Text(failure).foregroundStyle(Palette.amber)
          } else if state.checks[input.id] != nil {
            Text("Up to date")
          } else {
            Text(state.checking ? "Checking…" : "Nix checks this input during review.")
          }
          if let date = input.date {
            Text(date.formatted(date: .long, time: .omitted)).foregroundStyle(Palette.muted)
          }
        }
      }.textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(26)
    }
  }
}
