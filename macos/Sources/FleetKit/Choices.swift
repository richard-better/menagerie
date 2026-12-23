import Foundation
import Observation

/// What a choice offers now, as this device last read it.
public struct ChoiceState: Equatable, Sendable {
  /// What `list` came from. Another machine's or another setting's says nothing
  /// of this one's.
  public var plugin: ChoicePlugin?
  public var list: ChoiceList?
  public var problem: String?
  public var read: Date?
  /// The subject being changed, while it is.
  public var changing: String?
  public var reading = false
  init(plugin: ChoicePlugin, list: ChoiceList? = nil, read: Date? = nil) {
    self.plugin = plugin
    self.list = list
    self.read = read
  }
}

/// What there is to choose, and choosing it: the same on the Mac and the iPhone,
/// which differ in how they reach the machine.
@MainActor @Observable public final class Choices {
  public typealias Ask = (ChoiceRequest, ChoicePlugin) async throws -> ChoiceList
  private var states: [String: ChoiceState] = [:]
  public init() {}
  public subscript(id: String) -> ChoiceState? { states[id] }
  /// The state of `plugin` as it is set now.
  public subscript(plugin: ChoicePlugin) -> ChoiceState {
    states[plugin.id].flatMap { $0.plugin == plugin ? $0 : nil } ?? ChoiceState(plugin: plugin)
  }

  /// Reads what there is to choose, unless that was done a moment ago. Only what
  /// is on screen asks: each time is a connection to the machine.
  public func read(_ plugins: [ChoicePlugin], again: Bool = false, ask: Ask) async {
    for plugin in plugins {
      var state = self[plugin]
      let recent = state.read.map { Date.now.timeIntervalSince($0) < 60 } ?? false
      guard !state.reading, state.changing == nil, again || !recent else { continue }
      state.reading = true
      states[plugin.id] = state
      await update(plugin, .list, ask)
    }
  }
  /// Sets `option` for `subject`, if both are what the owner was looking at and
  /// the plugin is still among `current`: turned on, and set as it was.
  public func choose(
    _ option: String, for subject: String, _ plugin: ChoicePlugin,
    current: () async -> [ChoicePlugin], ask: Ask
  ) async {
    var state = self[plugin]
    guard state.changing == nil, let list = state.list,
      list.options.contains(where: { $0.id == option }),
      list.subjects.contains(where: { $0.id == subject })
    else { return }
    state.changing = subject
    states[plugin.id] = state
    let now = await current()
    guard now.contains(plugin) else {
      states[plugin.id] = nil
      await read(now.filter { $0.id == plugin.id }, ask: ask)
      return
    }
    await update(plugin, .choose(option: option, subject: subject), ask)
    let after = self[plugin]
    if after.problem == nil,
      after.list?.subjects.first(where: { $0.id == subject })?.option != option
    {
      states[plugin.id]?.problem = "It did not change."
    }
  }
  private func update(_ plugin: ChoicePlugin, _ request: ChoiceRequest, _ ask: Ask) async {
    var state = ChoiceState(plugin: plugin, list: self[plugin].list, read: .now)
    do {
      state.list = try await ask(request, plugin)
    } catch {
      state.problem = (error as? FleetError)?.description ?? error.localizedDescription
    }
    // Set to something else while it was asked: that has its own to show.
    if states[plugin.id]?.plugin == plugin { states[plugin.id] = state }
  }
}
