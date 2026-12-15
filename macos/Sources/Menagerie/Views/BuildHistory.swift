import MenagerieCore
import SwiftUI

struct BuildHistory: View {
  let model: Model
  @State private var selected: UUID?
  @State private var traces = [UUID: Trace]()
  var body: some View {
    let records = model.traceRecords.filter {
      guard $0.machine == model.selected && $0.fleet == model.fleetPath else { return false }
      if case .rollback = $0.action { return false }
      return true
    }.sorted { $0.start > $1.start }
    let generations = model.generations(model.selected)
    Group {
      if records.isEmpty {
        ContentUnavailableView(
          "No Saved Builds", systemImage: "hammer",
          description: Text("Builds run from this Mac will appear here."))
      } else if let selected, let trace = traces[selected] {
        VStack {
          Button("All Builds", systemImage: "chevron.left") { self.selected = nil }.frame(
            maxWidth: .infinity, alignment: .leading)
          TraceView(trace: trace)
        }
      } else {
        ScrollView {
          LazyVStack(spacing: 16) {
            ForEach(records) { record in
              let trace = traces[record.id]
              let builds = trace?.spans.filter { $0.kind == .build } ?? []
              let downloads = trace?.spans.filter { $0.kind == .download }.count ?? 0
              let slowest = builds.max {
                $0.duration(at: record.start) < $1.duration(at: record.start)
              }
              Button {
                selected = record.id
              } label: {
                VStack(alignment: .leading, spacing: 6) {
                  HStack {
                    if record.failure != nil {
                      Label("Failed", systemImage: "exclamationmark.circle").foregroundStyle(
                        Palette.amber)
                    }
                    if let gen = record.generation { Text("#\(gen)").fontWeight(.semibold) }
                    if case .build(let commit) = record.action {
                      Text(commit.prefix(8)).monospaced()
                    } else if let gen = record.generation,
                      let rev = generations.first(where: { $0.number == gen })?.rev
                    {
                      Text(rev.prefix(8)).monospaced()
                    } else {
                      Text(record.action.title).fontWeight(.medium)
                    }
                    Text(
                      record.start, format: .dateTime.year().month().day().hour().minute().second()
                    ).foregroundStyle(Palette.muted)
                    Spacer()
                    Text(durationText(record.duration)).monospacedDigit().fontWeight(.semibold)
                    Image(systemName: "chevron.right").font(.caption)
                  }
                  if let failure = record.failure {
                    Text(failure).foregroundStyle(Palette.amber).lineLimit(2).help(failure)
                  }
                  if trace != nil && (record.failure == nil || !builds.isEmpty || downloads > 0) {
                    HStack {
                      Text("\(builds.count) builds · \(downloads) downloads")
                      Spacer()
                      if let slowest {
                        Text(
                          "Longest build · \(slowest.name) · \(durationText(slowest.duration(at: record.start)))"
                        ).lineLimit(1).truncationMode(.middle)
                      }
                    }.font(.callout).foregroundStyle(Palette.muted)
                  }
                  Divider().padding(.top, 6)
                }.contentShape(.rect)
              }.buttonStyle(.plain).disabled(trace == nil)
            }
          }
        }
      }
    }.task(id: records.map(\.id)) {
      let store = model.traceStore
      let loaded = await Task.detached {
        var result = [UUID: Trace]()
        for record in records { result[record.id] = store.trace(record.id) }
        return result
      }.value
      if !Task.isCancelled { traces = loaded }
    }
  }
}
