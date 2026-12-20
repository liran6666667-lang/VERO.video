import SwiftUI

@main
struct VERO: App {
    @StateObject private var studio = Studio()
    @AppStorage("appearance") private var appearance = "浅色"

    var body: some Scene {
        Window("VERO", id: "workspace") {
            Workspace(studio: studio)
                .preferredColorScheme(appearance == "跟随系统" ? nil : appearance == "深色" ? .dark : .light)
                .onOpenURL { studio.load($0) }
                .onDisappear { studio.close() }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                    studio.close()
                }
        }
        .defaultSize(width: 1360, height: 818)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("打开视频…") { studio.choose() }.keyboardShortcut("o").disabled(studio.busy)
                Button("开始修复并导出") { studio.render(previewOnly: false) }
                    .keyboardShortcut("e").disabled(studio.busy || studio.clip == nil)
            }
            CommandGroup(after: .appInfo) {
                Button("开源许可…") {
                    if let url = Bundle.main.url(forResource: "Licenses", withExtension: "txt") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
            CommandGroup(replacing: .appSettings) {
                Button("设置…") { studio.settings.toggle() }.keyboardShortcut(",").disabled(studio.busy)
            }
        }
    }
}
