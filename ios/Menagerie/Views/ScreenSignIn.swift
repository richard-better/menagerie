import ScreenKit
import SwiftUI

/// Asks for the account that opens a machine's screen: the machine's own, not
/// Tailscale's.
struct ScreenSignIn: View {
  var screen: ScreenConnection
  var refused: String?
  var close: () -> Void
  @State private var user = ""
  @State private var password = ""
  @FocusState private var focus: Field?
  private enum Field { case user, password }
  var body: some View {
    NavigationStack {
      Form {
        Section {
          TextField("User name", text: $user)
            .textContentType(.username).textInputAutocapitalization(.never)
            .autocorrectionDisabled().submitLabel(.next)
            .focused($focus, equals: .user).onSubmit { focus = .password }
          SecureField("Password", text: $password)
            .textContentType(.password).submitLabel(.go)
            .focused($focus, equals: .password).onSubmit(signIn)
        } header: {
          if let refused { Text(refused).foregroundStyle(Palette.amber).textCase(nil) }
        } footer: {
          Text(
            "Your account on \(screen.machine). It is kept in this iPhone’s keychain. For a Linux "
              + "screen with only a password, leave the user name empty.")
        }
      }
      .scrollContentBackground(.hidden).background(Palette.background)
      .navigationTitle(screen.machine)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button(role: .close, action: close) }
        ToolbarItem(placement: .confirmationAction) {
          Button("Connect", action: signIn).disabled(password.isEmpty)
        }
      }
    }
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
