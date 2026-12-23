import MenagerieCore
import SwiftUI

/// What a plugin lets its owner set. A value is kept when its field is left or
/// Return pressed, and an empty field goes back to the default.
struct PluginSettings: View {
  var model: Model
  var plugin: LocalPlugin
  var body: some View {
    ForEach(plugin.settings) { setting in
      PluginSettingField(setting: setting, value: plugin.values[setting.name] ?? "") { value in
        Task { await model.set(plugin, setting.name, to: value) }
      }
      .padding(.leading, 16)
    }
  }
}
