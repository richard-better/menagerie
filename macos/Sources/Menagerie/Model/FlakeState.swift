import AppKit
import MenagerieCore
import Observation

@MainActor @Observable final class FlakeState {
  private(set) var avatars: [String: NSImage] = [:]
  var owners: Set<String> { Set(lock?.inputs.compactMap(\.owner) ?? []) }

  func loadAvatars() async {
    let wanted = owners
    avatars = avatars.filter { wanted.contains($0.key) }
    await forEachInput(wanted.filter { avatars[$0] == nil }.sorted()) { owner in
      guard let url = URL(string: "https://github.com/\(owner).png?size=72"),
        let (data, _) = try? await URLSession.shared.data(from: url), !Task.isCancelled
      else { return }
      avatars[owner] = NSImage(data: data)
    }
  }

  /// Each worker takes the next input on the main actor, then suspends during I/O.
  private func forEachInput<Item: Sendable>(
    _ items: [Item], perform: @MainActor (Item) async -> Void
  ) async {
    let queue = InputQueue(items)
    async let first: Void = queue.drain(perform)
    async let second: Void = queue.drain(perform)
    async let third: Void = queue.drain(perform)
    await queue.drain(perform)
    _ = await (first, second, third)
  }

  @MainActor private final class InputQueue<Item: Sendable> {
    private var remaining: IndexingIterator<[Item]>
    init(_ items: [Item]) { remaining = items.makeIterator() }
    func drain(_ perform: @MainActor (Item) async -> Void) async {
      while !Task.isCancelled, let item = remaining.next() { await perform(item) }
    }
  }

  var lock: FlakeLock?
  var checks: [String: FlakeCheck] = [:]
  var failures: [String: String] = [:]
  var checking = false
  var error: String?
  var selection = Set<String>()
  func available(_ input: FlakeLock.Input) -> Bool {
    guard input.canUpdate, let check = checks[input.id] else { return false }
    return check.head != input.revision
  }

  func selectable(_ input: FlakeLock.Input) -> Bool {
    input.canUpdate && (checks[input.id] == nil || available(input))
  }

  var orderedInputs: [FlakeLock.Input] {
    let inputs = lock?.inputs ?? []
    if checking { return inputs }
    func rank(_ input: FlakeLock.Input) -> Int {
      if available(input) { return 0 }
      if selectable(input) { return 1 }
      return input.canUpdate ? 2 : 3
    }
    return inputs.sorted { rank($0) < rank($1) }
  }

  var targets: [String] {
    (lock?.inputs ?? []).filter { selectable($0) && selection.contains($0.id) }.map(\.id)
  }
  var refresh = UUID()
  private var initializedSelection = false
  private var last: Date?
  private var checkout: [String] = []
  private var generation = UUID()

  func load(
    _ repo: String, branch: String, force: Bool,
    check: @escaping @Sendable (FlakeLock.Input, Cancellation) async throws -> FlakeCheck =
      FlakeCheck.check
  ) async {
    let token = UUID()
    generation = token
    let cancel = Cancellation()
    checking = true
    error = nil
    defer { if token == generation { checking = false } }
    do {
      let next = try await Task.detached { try FlakeLock.read(repo) }.value
      guard generation == token, !Task.isCancelled else { return }
      let same = checkout == [repo, branch] && lock?.inputs == next.inputs
      lock = next
      if same, !force, let last, Date().timeIntervalSince(last) < 1800 { return }
      if !same {
        selection.removeAll()
        initializedSelection = false
      }
      checkout = [repo, branch]
      last = nil
      checks.removeAll()
      failures.removeAll()
      let targets = next.inputs.filter {
        $0.canUpdate && $0.repository != nil && $0.revision != nil
      }
      await withTaskCancellationHandler {
        await forEachInput(targets) { input in
          guard generation == token else { return }
          do {
            let result = try await check(input, cancel)
            if generation == token && !Task.isCancelled { checks[input.id] = result }
          } catch {
            if generation == token && !Task.isCancelled {
              failures[input.id] = String(describing: error)
            }
          }
        }
      } onCancel: {
        cancel.cancel()
      }
      if generation == token && !Task.isCancelled {
        last = Date()
        if initializedSelection {
          selection = Set(self.targets)
        } else {
          initializedSelection = true
          selection = Set(
            next.inputs.filter { available($0) && checks[$0.id]?.diverged == false }.map(\.id))
        }
      }
    } catch {
      guard generation == token else { return }
      lock = nil
      self.error = String(describing: error)
    }
  }
}
