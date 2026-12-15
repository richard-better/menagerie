import MenagerieCore
import SwiftUI

struct SSHAccounts: View {
  let model: Model
  let open: (String?) -> Void
  @State private var asking = false
  @State private var login = ""
  var body: some View {
    Menu {
      Section("Connect to \(model.selected) as") {
        account(nil)
        ForEach(model.additionalLogins, id: \.self) { user in account(user) }
      }
      Button("Other User…") {
        login = ""
        asking = true
      }
    } label: {
      if model.focus == .terminal {
        Text("Switch User")
      } else {
        Label("SSH", systemImage: "terminal").labelStyle(.titleAndIcon)
      }
    }
    .fixedSize()
    .alert("Connect to \(model.selected)", isPresented: $asking) {
      TextField("Username", text: $login)
      Button("Connect") { open(login == model.defaultLogin ? nil : login) }
        .disabled(!Machine.validSSHUser(login))
      Button("Cancel", role: .cancel) {}
    }
  }

  private func account(_ user: String?) -> some View {
    let id = TerminalID(model.selected, user: user)
    let name = user ?? model.defaultLogin.map { "\($0) (default)" } ?? "Default"
    let current = model.focus == .terminal && model.terminalID == id
    let running = model.terminals[id]?.transport.finished == false
    return Button {
      open(user)
    } label: {
      if current {
        Label(name, systemImage: "checkmark")
      } else {
        Text(running ? "Resume \(name)" : name)
      }
    }
  }
}
