import FleetKit
import Foundation
import Observation
@_exported import rootshellVNC

/// A machine's screen, from asking who signs in to showing it. The library
/// keeps the connection, and makes it again when it drops.
@MainActor @Observable public final class ScreenConnection: Identifiable {
  public enum Phase: Equatable {
    /// Needs an account, and why the last one was refused, if it was.
    case signIn(refused: String?)
    case connecting
    case showing
    case failed(String)
    case ended
  }
  public let machine: String
  public let address: ScreenAddress
  public let session: VNCSession
  /// Carries the clipboard to the machine and back, when asked to.
  @ObservationIgnored public private(set) lazy var clipboard = VNCClipboardSynchronizer(
    session: session)
  /// What is known before the library has a connection to report on.
  private var before: Phase = .connecting
  @ObservationIgnored private var attempt: Task<Void, Never>?

  /// An account known without asking: neither read from the keychain nor kept.
  @ObservationIgnored private let account: ScreenCredentials?

  public init(machine: String, address: ScreenAddress, account: ScreenCredentials? = nil) {
    self.machine = machine
    self.address = address
    self.account = account
    session = VNCSession(configuration: Self.configuration(highPerformance: false))
  }
  /// Standard quality shows the screen the machine already has, over the
  /// connection the password went through. High Performance is Apple's video
  /// over UDP, for a network that can carry it, which the library draws only
  /// on iPhone.
  private static func configuration(highPerformance: Bool) -> VNCConfiguration {
    VNCConfiguration(
      videoQualityMode: highPerformance ? .adaptive : .standard, displaySizingMode: .remoteDisplay,
      enableRemoteAudio: false, promptForLoginPasswordAtLoginWindow: true)
  }

  public var phase: Phase {
    switch session.connectionState {
    // A connection that drops is made again behind the last picture.
    case .connected, .reconnecting: .showing
    // Signing in reports its own failures; one after that ended for good.
    case .failed(let why) where before == .ended: .failed(why)
    // The library says it has connected a moment before the screen is there.
    case .connecting where before == .ended: .connecting
    case .idle, .connecting, .disconnecting, .disconnected, .failed: before
    }
  }
  /// The account to offer in the form.
  public var suggestedUser: String {
    ScreenCredentials.saved(for: address)?.user ?? address.user ?? ""
  }

  /// Signs in with the account given or saved for the machine, or asks for one.
  public func start() {
    guard let saved = account ?? ScreenCredentials.saved(for: address) else {
      before = .signIn(refused: nil)
      return
    }
    connect(saved, save: false)
  }
  public func signIn(user: String, password: String) {
    connect(ScreenCredentials(user: user, password: password), save: true)
  }
  private func connect(_ credentials: ScreenCredentials, save: Bool) {
    attempt?.cancel()
    before = .connecting
    attempt = Task {
      do {
        try await session.connect(
          credentials: VNCCredentials(
            host: address.host, port: address.port, password: credentials.password,
            username: credentials.user.isEmpty ? nil : credentials.user))
        guard !Task.isCancelled else { return }
        if save { credentials.save(for: address) }
        // Where it goes once the connection ends for good.
        before = .ended
      } catch is CancellationError {
      } catch VNCError.authenticationFailed {
        guard !Task.isCancelled else { return }
        // Whatever was saved no longer opens it.
        if !save { ScreenCredentials.forget(address) }
        before = .signIn(refused: "\(machine) did not accept that account.")
      } catch {
        guard !Task.isCancelled else { return }
        before = .failed(error.localizedDescription)
      }
    }
  }
  public var highPerformance: Bool {
    get { session.configuration.videoQualityMode == .adaptive }
    set { _ = session.reconnect(with: Self.configuration(highPerformance: newValue)) }
  }
  public func end() {
    attempt?.cancel()
    session.disconnect()
    before = .ended
  }
}
