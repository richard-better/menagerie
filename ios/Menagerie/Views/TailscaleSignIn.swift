import AuthenticationServices
import SwiftUI

/// Opens Tailscale's sign-in page when Tailscale holds a connection for a
/// check, and closes it once the connection goes on. The page opens in a web
/// authentication session, which shares Safari's sign-in to Tailscale, so the
/// app stays in front and its connection stays open while it waits.
struct TailscaleSignInPresenter: ViewModifier {
  @Environment(FleetStore.self) private var store
  @State private var session = SignInSession()
  func body(content: Content) -> some View {
    content.onChange(of: store.pendingSignIn) { _, url in
      if let url {
        session.open(url) { store.signInDismissed = url }
      } else {
        session.close()
      }
    }
  }
}

/// The web authentication session showing Tailscale's sign-in page. Nothing
/// calls back: the page approves the connection, and the app closes it.
@MainActor final class SignInSession: NSObject, ASWebAuthenticationPresentationContextProviding {
  private var session: ASWebAuthenticationSession?
  private var url: URL?
  func open(_ url: URL, dismissed: @escaping @MainActor () -> Void) {
    guard url != self.url else { return }
    close()
    self.url = url
    let session = ASWebAuthenticationSession(url: url, callback: .customScheme("menagerie")) {
      [weak self] _, _ in
      DispatchQueue.main.async {
        MainActor.assumeIsolated {
          // Closed by the person, not by the app once the connection went on.
          guard self?.url == url else { return }
          self?.url = nil
          self?.session = nil
          dismissed()
        }
      }
    }
    session.presentationContextProvider = self
    session.prefersEphemeralWebBrowserSession = false
    self.session = session
    session.start()
  }
  func close() {
    url = nil
    session?.cancel()
    session = nil
  }
  nonisolated func presentationAnchor(for session: ASWebAuthenticationSession)
    -> ASPresentationAnchor
  {
    MainActor.assumeIsolated {
      // The app opens the session from its one window, which is there.
      let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
      return scenes.flatMap(\.windows).first(where: \.isKeyWindow)
        ?? ASPresentationAnchor(windowScene: scenes[0])
    }
  }
}
