import FleetKit
import Foundation
import Network

/// Shares a `DemoDesktop` over VNC to this iPhone alone, on loopback, so the
/// demo's Screen is the real one: the same connection, picture, pointer and
/// keyboard as with a machine. It speaks as much of RFB 3.8 as the app's own
/// screen library asks for.
@MainActor final class DemoScreenServer {
  private let machine: String
  private let desktop: DemoDesktop
  private var listener: NWListener?
  private var connection: NWConnection?
  private var stage = Stage.version
  private var received = Data()
  /// The viewer has asked for what changes next.
  private var wanted = false
  private var clock: Task<Void, Never>?

  private enum Stage { case version, security, start, running }

  init?(machine: String) {
    guard let desktop = DemoDesktop(machine: machine) else { return nil }
    self.machine = machine
    self.desktop = desktop
  }

  /// Where it listens, once it does.
  func address() async -> ScreenAddress? {
    if let port = listener?.port, listener?.state == .ready {
      return ScreenAddress(host: "127.0.0.1", port: port.rawValue)
    }
    listener?.cancel()
    let parameters = NWParameters.tcp
    parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
    guard let listener = try? NWListener(using: parameters) else { return nil }
    self.listener = listener
    listener.newConnectionHandler = { [weak self] connection in
      MainActor.assumeIsolated { self?.accept(connection) }
    }
    let ready = await withCheckedContinuation { done in
      var waiting = true
      listener.stateUpdateHandler = { state in
        MainActor.assumeIsolated {
          guard waiting else { return }
          switch state {
          case .ready:
            waiting = false
            done.resume(returning: true)
          case .failed, .cancelled:
            waiting = false
            done.resume(returning: false)
          default: break
          }
        }
      }
      listener.start(queue: .main)
    }
    guard ready, let port = listener.port else { return nil }
    return ScreenAddress(host: "127.0.0.1", port: port.rawValue)
  }

  private func accept(_ new: NWConnection) {
    connection?.cancel()
    clock?.cancel()
    connection = new
    stage = .version
    received = Data()
    wanted = false
    new.start(queue: .main)
    send(Data("RFB 003.008\n".utf8))
    receive(new)
    clock = Task { [weak self] in
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(1))
        self?.desktop.tick()
        self?.update()
      }
    }
  }
  private func receive(_ connection: NWConnection) {
    connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) {
      [weak self] data, _, ended, error in
      MainActor.assumeIsolated {
        guard let self, self.connection === connection else { return }
        if let data { self.received.append(data) }
        while self.step() {}
        if ended || error != nil { self.hangUp() } else { self.receive(connection) }
      }
    }
  }
  private func hangUp() {
    clock?.cancel()
    connection?.cancel()
    connection = nil
  }

  // MARK: The protocol

  /// The next `count` bytes, or nil until they have all come.
  private func take(_ count: Int) -> [UInt8]? {
    guard received.count >= count else { return nil }
    let bytes = [UInt8](received.prefix(count))
    received = Data(received.dropFirst(count))
    return bytes
  }
  /// Answers one message, if a whole one has come.
  private func step() -> Bool {
    switch stage {
    case .version:
      guard take(12) != nil else { return false }
      // One way to sign in: none.
      send(Data([1, 1]))
      stage = .security
    case .security:
      guard take(1) != nil else { return false }
      send(Data(count: 4))
      stage = .start
    case .start:
      guard take(1) != nil else { return false }
      var hello = Data()
      hello.append(big: UInt16(DemoDesktop.width))
      hello.append(big: UInt16(DemoDesktop.height))
      // 32 bits a pixel, 24 used, least significant byte first: blue, green, red.
      hello.append(contentsOf: [32, 24, 0, 1, 0, 255, 0, 255, 0, 255, 16, 8, 0, 0, 0, 0])
      hello.append(big: UInt32(machine.utf8.count))
      hello.append(contentsOf: machine.utf8)
      send(hello)
      stage = .running
    case .running: return message()
    }
    return true
  }
  private func message() -> Bool {
    guard let kind = received.first else { return false }
    let start = received.startIndex
    switch kind {
    // The pixel format: the library asks for the one already offered.
    case 0: return take(20) != nil
    case 2:
      guard received.count >= 4 else { return false }
      let count = Int(received[start + 2]) << 8 | Int(received[start + 3])
      return take(4 + count * 4) != nil
    case 3:
      guard let bytes = take(10) else { return false }
      if bytes[1] == 0 { desktop.changeAll() }
      wanted = true
      update()
    case 4:
      guard let bytes = take(8) else { return false }
      if bytes[1] != 0 {
        desktop.press(key: bytes[4...].reduce(0) { $0 << 8 | UInt32($1) })
        update()
      }
    case 5:
      guard let bytes = take(6) else { return false }
      let x = Int(bytes[2]) << 8 | Int(bytes[3])
      let y = Int(bytes[4]) << 8 | Int(bytes[5])
      desktop.pointer(at: CGPoint(x: x, y: y), pressed: bytes[1] & 1 != 0)
      update()
    case 6:
      guard received.count >= 8 else { return false }
      let count = received[(start + 4)..<(start + 8)].reduce(0) { $0 << 8 | Int($1) }
      guard count <= 1 << 20 else {
        hangUp()
        return false
      }
      guard let bytes = take(8 + count) else { return false }
      desktop.paste(String(bytes[8...].map { Character(UnicodeScalar($0)) }))
      update()
    default:
      // Its length is unknown, and so is where the next one starts.
      hangUp()
      return false
    }
    return true
  }
  /// Sends what changed, once the viewer has asked for it.
  private func update() {
    guard wanted, let (rect, pixels) = desktop.draw() else { return }
    wanted = false
    var update = Data([0, 0, 0, 1])
    for side in [rect.minX, rect.minY, rect.width, rect.height] {
      update.append(big: UInt16(side))
    }
    // As plain pixels.
    update.append(big: UInt32(0))
    update.append(pixels)
    send(update)
  }
  private func send(_ data: Data) {
    connection?.send(content: data, completion: .idempotent)
  }
}

extension Data {
  fileprivate mutating func append<T: FixedWidthInteger>(big value: T) {
    Swift.withUnsafeBytes(of: value.bigEndian) { append(contentsOf: $0) }
  }
}
