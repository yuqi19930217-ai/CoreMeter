import SwiftUI

struct SettingsView: View {
    @ObservedObject var state: AppState

    var body: some View {
        Form {
            Section("显示") {
                Toggle("显示桌面卡片", isOn: $state.desktopCardVisible)
                Button("重置卡片位置") { state.resetCardPosition() }
            }
            Section("启动") {
                Toggle(
                    "登录时启动",
                    isOn: Binding(
                        get: { state.launchAtLoginEnabled },
                        set: { state.setLaunchAtLogin($0) }
                    )
                )
            }
            Section("刷新") {
                LabeledContent("桌面卡片", value: "5 秒")
                LabeledContent("菜单栏面板", value: "1 秒")
            }
            if let error = state.lastSettingsError {
                Text(error).foregroundStyle(.red)
            }
        }
        .formStyle(.grouped)
        .frame(width: 420, height: 300)
    }
}
