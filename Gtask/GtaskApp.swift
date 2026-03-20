//
//  GtaskApp.swift
//  Gtask
//

import SwiftUI

@main
struct GtaskApp: App {
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            ContentView(authManager: appState.authManager, api: appState.api)
        }
        .defaultSize(width: 800, height: 600)
        .commands {
            // 移除不需要的默认菜单项
            CommandGroup(replacing: .newItem) { }
            CommandGroup(replacing: .saveItem) { }
            CommandGroup(replacing: .printItem) { }
            CommandGroup(replacing: .undoRedo) { }
            CommandGroup(replacing: .pasteboard) { }
            CommandGroup(replacing: .textEditing) { }
            CommandGroup(replacing: .textFormatting) { }
            CommandGroup(replacing: .toolbar) { }
            CommandGroup(replacing: .sidebar) { }
            CommandGroup(replacing: .help) { }
        }
        .commands {
            // 自定义「任务」菜单
            TaskCommands(appState: appState)
        }
    }
}

/// 自定义菜单命令
struct TaskCommands: Commands {
    @ObservedObject var appState: AppState

    var body: some Commands {
        CommandMenu("任务") {
            Button("刷新全部列表") {
                Task {
                    await appState.api.fetchTaskLists()
                }
            }
            .keyboardShortcut("r", modifiers: .command)

            Divider()

            Button("退出登录") {
                appState.authManager.signOut()
            }
            .disabled(!appState.authManager.isAuthenticated)
        }
    }
}

@MainActor
class AppState: ObservableObject {
    let authManager: AuthManager
    let api: GoogleTasksAPI

    init() {
        let auth = AuthManager()
        self.authManager = auth
        self.api = GoogleTasksAPI(authManager: auth)
    }
}
