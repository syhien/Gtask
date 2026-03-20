//
//  ContentView.swift
//  Gtask
//

import SwiftUI

struct ContentView: View {
    @ObservedObject var authManager: AuthManager
    @ObservedObject var api: GoogleTasksAPI

    @State private var selectedList: TaskList?

    var body: some View {
        Group {
            if authManager.isAuthenticated {
                mainView
            } else {
                LoginView(authManager: authManager)
            }
        }
    }

    private var mainView: some View {
        NavigationSplitView {
            sidebar
        } detail: {
            detailView
        }
        .navigationSplitViewStyle(.balanced)
        .frame(minWidth: 700, minHeight: 500)
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Menu {
                    Button("刷新全部") {
                        Task { await api.fetchTaskLists() }
                    }
                    Divider()
                    Button("退出登录", role: .destructive) {
                        authManager.signOut()
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .task {
            await api.fetchTaskLists()
        }
    }

    private var sidebar: some View {
        List(api.taskLists, selection: $selectedList) { list in
            NavigationLink(value: list) {
                HStack(spacing: 8) {
                    Image(systemName: "list.bullet")
                        .foregroundColor(.blue)
                    Text(list.title)
                        .lineLimit(1)

                    Spacer()

                    let count = api.tasksForList(list.id).count
                    if count > 0 {
                        Text("\(count)")
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.secondary.opacity(0.2))
                            .cornerRadius(8)
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .navigationSplitViewColumnWidth(min: 180, ideal: 220, max: 320)
        .overlay {
            if api.isLoading && api.taskLists.isEmpty {
                ProgressView("正在加载…")
            }
        }
    }

    @ViewBuilder
    private var detailView: some View {
        if let list = selectedList {
            TaskListView(taskList: list, api: api)
        } else if let first = api.taskLists.first {
            TaskListView(taskList: first, api: api)
                .onAppear { selectedList = first }
        } else if !api.isLoading {
            VStack(spacing: 12) {
                Image(systemName: "tray")
                    .font(.system(size: 40))
                    .foregroundColor(.secondary.opacity(0.5))
                Text("选择一个任务列表")
                    .font(.headline)
                    .foregroundColor(.secondary)
            }
        }
    }
}
