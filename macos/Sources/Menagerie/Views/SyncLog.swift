import AppKit
import SwiftUI

/// A sync or rollback in focus, drawn as the terminal is: its output edge to
/// edge in the terminal's font and colours, following new lines as they arrive,
/// with a failure's reason at the end. Its state and actions are in the toolbar.
struct SyncLog: View {
  var job: Job?
  @AppStorage(TerminalGridView.fontSizeKey) private var fontSize = Double(
    TerminalGridView.defaultFontSize)
  var body: some View {
    ScrollView {
      log
        .font(Font(TerminalGridView.font(size: CGFloat(fontSize))))
        .foregroundStyle(Color(nsColor: TerminalGridView.foreground))
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
        // The terminal's own margins: the grid's inset, plus the panel's on the
        // sides and bottom.
        .padding(.horizontal, PanelTerminal.inset).padding(.top, TerminalGridView.inset)
        .padding(.bottom, PanelTerminal.inset)
    }
    .defaultScrollAnchor(.bottom)
    .background(Color(nsColor: TerminalGridView.background))
    .environment(\.colorScheme, .dark)
  }
  private var log: Text {
    guard let job else {
      return Text("No sync has run on this machine.").foregroundStyle(.secondary)
    }
    var text = Text(job.text.isEmpty && job.running ? "Starting…" : job.text)
    if !job.running, let result = job.result, result != "Succeeded" {
      text = Text(
        "\(text)\(job.text.hasSuffix("\n") || job.text.isEmpty ? "" : "\n")\(Text(result).foregroundStyle(Palette.amber))"
      )
    }
    return text
  }
}
