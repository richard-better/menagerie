import Foundation
import MenagerieCore

extension Model {
  /// The owner's sync plugins turned on here, by name.
  var syncPlugins: [String: SyncPlugin] {
    Dictionary(
      plugins.compactMap(\.syncPlugin).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
  }
  /// Whether `name` syncs with a plugin of the owner's.
  func usesOwnPlugin(_ name: String) -> Bool {
    guard let preset = fleet?.machines[name]?.sync?.preset else { return false }
    return preset != .custom && !preset.isNix
  }
  /// Whether `name` can go back to a generation, or to an older commit.
  func canChange(_ name: String, to action: Deployment.Action) -> Bool {
    guard let sync = fleet?.machines[name]?.sync else { return false }
    return
      (try? RebuildScript.steps(action, plugin: RebuildScript.plugin(sync, from: syncPlugins)))
      != nil
  }
  /// Reads this Mac's plugins again. One that cannot be read leaves none on:
  /// what is approved is not guessed at.
  func readPlugins() async {
    guard let store = pluginStore else { return }
    do {
      let read = try await store.list()
      if plugins != read { plugins = read }
      pluginProblem = nil
    } catch {
      plugins = []
      pluginProblem = (error as? FleetError)?.description ?? error.localizedDescription
    }
  }
  func turn(_ plugin: LocalPlugin, on: Bool) async {
    await changePlugins { store in
      if on { try await store.turnOn(plugin) } else { try await store.turnOff(plugin.id) }
    }
  }
  func set(_ plugin: LocalPlugin, _ setting: String, to value: String?) async {
    await changePlugins { try await $0.set(setting, of: plugin.id, to: value) }
  }
  private func changePlugins(_ change: (LocalPlugins) async throws -> Void) async {
    guard let store = pluginStore else { return }
    var failure: String?
    do { try await change(store) } catch {
      failure = (error as? FleetError)?.description ?? error.localizedDescription
    }
    await readPlugins()
    if let failure { pluginProblem = failure }
  }
}
