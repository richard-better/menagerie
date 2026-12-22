import ScreenKit
import SwiftUI

/// Asks for the account that opens a machine's screen: the machine's own, not
/// Tailscale's.
struct ScreenSignIn: View {
  var screen: ScreenConnection
  var refused: String?
  @State private var user = ""
  @State private var password = ""
  @FocusState private var focus: Field?
  private enum Field { case user, password }
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      VStack(alignment: .leading, spacing: 4) {
        Text("Sign In to \(screen.machine)").font(.title2.bold())
        Text(refused ?? "Your account there. It is kept in this Mac’s keychain.")
          .foregroundStyle(refused == nil ? Palette.muted : Palette.amber)
      }
      VStack(spacing: 8) {
        TextField("User name, if it asks for one", text: $user).textContentType(.username)
          .focused($focus, equals: .user)
        SecureField("Password", text: $password).textContentType(.password)
          .focused($focus, equals: .password)
      }
      .textFieldStyle(.roundedBorder).controlSize(.large).onSubmit(signIn)
      HStack {
        Spacer()
        Button("Connect", action: signIn).keyboardShortcut(.defaultAction)
          .buttonStyle(.glassProminent).tint(Palette.tint).controlSize(.large)
          .disabled(password.isEmpty)
      }
    }
    .frame(width: 320)
    .onAppear {
      user = screen.suggestedUser
      focus = user.isEmpty ? .user : .password
    }
  }
  private func signIn() {
    guard !password.isEmpty else { return }
    screen.signIn(user: user, password: password)
  }
}
