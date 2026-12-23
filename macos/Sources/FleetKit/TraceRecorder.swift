import Foundation

/// Builds a job's trace from its log, line by line, each with the time it was
/// written. A step marker (`▸ …`) starts a step; a line a tool prints to
/// announce what it does next, ending in `...` as nix-darwin's and NixOS's
/// activations and `darwin-rebuild` do, starts a section; Nix's own events
/// give the evaluation, the builds and the downloads, and a sync's own
/// (`TaskEvent`) whatever it times. A line it does not recognise changes nothing, so new wording loses detail, never the trace.
public struct TraceRecorder: Sendable {
  public private(set) var trace = Trace()
  /// The most spans kept; a rebuild downloading everything has a few thousand.
  static let limit = 10_000
  /// Nix activities with a span, by Nix's id.
  private var activities: [UInt64: Int] = [:]
  /// The phase each build is in, by the build's span.
  private var phases: [Int: Int] = [:]
  /// The spans that gather many short activities, such as downloads, by
  /// their kind and parent, and how many of their activities run.
  private var groups: [Group: Int] = [:]
  private var running: [Int: Int] = [:]
  private struct Group: Hashable {
    var kind: Trace.Span.Kind
    var parent: Int
  }
  /// What gathered activities each have; they are not spans of their own.
  private var members: [UInt64: Int] = [:]
  /// The work a sync has said is under way, by the name it gave it.
  private var tasks: [String: Int] = [:]
  private var step: Int?
  private var section: Int?
  private var evaluation: Int?
  private var realisation: Int?
  public init() {}

  public static let stepMarker = "▸ "
  public mutating func step(_ label: String, at time: Date) {
    begin(at: time)
    if let step { close(step, at: time) }
    section = nil
    tasks = [:]
    step = add(.step, label, parent: nil, at: time)
  }
  /// A line that is not Nix's. `text` is as written, carriage returns and all.
  public mutating func line(_ text: Substring, at time: Date) {
    begin(at: time)
    let shown = text.split(separator: "\r", omittingEmptySubsequences: false).last ?? text
    let line = shown.trimmingCharacters(in: .whitespaces)
    // A sync that times its own work says better what it is doing.
    guard tasks.isEmpty, line.hasSuffix("..."), line.count > 3, line.count <= 120 else { return }
    if let section { close(section, at: time) }
    section = add(.section, String(line.dropLast(3)), parent: step, at: time)
  }
  mutating func task(_ event: TaskEvent, at time: Date) {
    begin(at: time)
    switch event {
    case .start(let id, let name, let work, let parent):
      if let same = tasks.removeValue(forKey: id) { close(same, at: time) }
      if tasks.isEmpty, let section {
        close(section, at: time)
        self.section = nil
      }
      guard let index = add(.task, name, parent: parent.flatMap { tasks[$0] } ?? step, at: time)
      else { return }
      trace.spans[index].work = work
      tasks[id] = index
    case .stop(let id):
      guard let index = tasks.removeValue(forKey: id) else { return }
      close(index, at: time)
      // Work inside it ended with it.
      tasks = tasks.filter { trace.spans[$0.value].end == nil }
    }
  }
  mutating func nix(_ event: NixEvent, at time: Date) {
    begin(at: time)
    switch event {
    case .start(let activity): start(activity, at: time)
    case .stop(let id):
      if let group = members.removeValue(forKey: id) {
        leave(group, at: time)
        return
      }
      guard let index = activities.removeValue(forKey: id) else { return }
      close(index, at: time)
      if let phase = phases.removeValue(forKey: index) { close(phase, at: time) }
      if index == evaluation { evaluation = nil }
      if index == realisation { realisation = nil }
    case .phase(let id, let phase):
      guard let build = activities[id] else { return }
      if let previous = phases[build] { close(previous, at: time) }
      phases[build] = add(.phase, phase, parent: build, at: time)
    case .message: break
    }
  }
  /// Ends every span still running, as the job ends.
  public mutating func finish(at time: Date) {
    begin(at: time)
    for index in trace.spans.indices where trace.spans[index].end == nil {
      trace.spans[index].end = time
    }
    trace.end = time
    activities = [:]
    members = [:]
    phases = [:]
    tasks = [:]
    step = nil
    section = nil
  }

  private mutating func start(_ activity: NixEvent.Activity, at time: Date) {
    let container = section ?? step
    switch activity.type {
    case .unknown where activity.text.hasPrefix("evaluating "):
      evaluation = track(activity, .evaluation, "Evaluate", parent: container, at: time)
    case .unknown where activity.level <= 3 && !activity.text.isEmpty,
      .fileTransfer where activity.parent == 0:
      track(activity, .fetch, activity.text, parent: evaluation ?? container, at: time)
    case .realise:
      realisation = track(activity, .realisation, "Build", parent: container, at: time)
    case .build:
      let drv = activity.fields.first ?? activity.text
      track(
        activity, .build, Self.storeName(drv, dropping: ".drv"), parent: realisation ?? container,
        at: time)
    case .substitute:
      let path = activity.fields.first ?? activity.text
      guard let group = join(.downloads, "Download", parent: realisation ?? container, at: time)
      else { return }
      let from = activity.fields.dropFirst().first.map { "from " + $0 }
      track(activity, .download, Self.storeName(path), detail: from, parent: group, at: time)
    case .queryPathInfo:
      // One for each path and cache: too many to show, so only together.
      guard members.count < Self.limit else {
        trace.dropped += 1
        return
      }
      guard
        let group = join(
          .cacheQueries, "Check binary caches", parent: realisation ?? container, at: time)
      else { return }
      members[activity.id] = group
    default:
      break
    }
  }
  @discardableResult private mutating func track(
    _ activity: NixEvent.Activity, _ kind: Trace.Span.Kind, _ name: String,
    detail: String? = nil, parent: Int?, at time: Date
  ) -> Int? {
    guard
      let index = add(
        kind, name, detail: detail ?? (activity.text.isEmpty ? nil : activity.text),
        parent: parent, at: time)
    else { return nil }
    activities[activity.id] = index
    return index
  }
  private mutating func add(
    _ kind: Trace.Span.Kind, _ name: String, detail: String? = nil, parent: Int?, at time: Date
  ) -> Int? {
    guard trace.spans.count < Self.limit else {
      trace.dropped += 1
      return nil
    }
    let index = trace.spans.count
    trace.spans.append(
      Trace.Span(
        id: index, parent: parent, kind: kind, name: name, detail: detail, start: time))
    // A rebuild followed again after a restart replays lines older than the
    // step that follows it.
    var ancestor = parent
    while let next = ancestor, time < trace.spans[next].start {
      trace.spans[next].start = time
      ancestor = trace.spans[next].parent
    }
    return index
  }
  /// The group of `kind` under `parent`, started or running again, with one
  /// more activity running in it.
  private mutating func join(
    _ kind: Trace.Span.Kind, _ name: String, parent: Int?, at time: Date
  ) -> Int? {
    guard let parent else { return nil }
    let key = Group(kind: kind, parent: parent)
    guard let group = groups[key] ?? add(kind, name, parent: parent, at: time) else { return nil }
    groups[key] = group
    running[group, default: 0] += 1
    trace.spans[group].end = nil
    return group
  }
  /// One activity of `group` ended; the group ends with its last.
  private mutating func leave(_ group: Int, at time: Date) {
    guard let count = running[group], count > 0 else { return }
    running[group] = count - 1
    if count == 1 { trace.spans[group].end = time }
  }
  /// Ends the span at `index` and whatever still runs inside it.
  private mutating func close(_ index: Int, at time: Date) {
    guard trace.spans[index].end == nil else { return }
    for child in trace.spans.indices.dropFirst(index + 1)
    where trace.spans[child].parent == index && trace.spans[child].end == nil {
      close(child, at: time)
    }
    trace.spans[index].end = time
    if let group = trace.spans[index].parent, running[group] != nil { leave(group, at: time) }
  }
  private mutating func begin(at time: Date) {
    if trace.start.map({ time < $0 }) ?? true { trace.start = time }
  }
  /// `/nix/store/<hash>-hello-2.12.drv` as `hello-2.12`.
  static func storeName(_ path: String, dropping suffix: String = "") -> String {
    var name = Substring(path.split(separator: "/").last ?? Substring(path))
    if let dash = name.firstIndex(of: "-"), name.distance(from: name.startIndex, to: dash) == 32 {
      name = name[name.index(after: dash)...]
    }
    if !suffix.isEmpty, name.hasSuffix(suffix) { name = name.dropLast(suffix.count) }
    return String(name)
  }
}
