//
//  TaskListView.swift
//  Gtask
//

import SwiftUI

struct TaskListView: View {
    let taskList: TaskList
    @ObservedObject var api: GoogleTasksAPI

    @State private var showNewTask = false
    @State private var selectedTask: GoogleTask?
    @State private var showCompleted = false

    var body: some View {
        VStack(spacing: 0) {
            // Toolbar
            HStack {
                Text(taskList.title)
                    .font(.title2)
                    .fontWeight(.semibold)

                Spacer()

                Toggle(isOn: $showCompleted) {
                    Image(systemName: "eye")
                        .font(.caption)
                }
                .toggleStyle(.checkbox)
                .help("显示已完成任务")
                .onChange(of: showCompleted) { _, newValue in
                    Task {
                        await api.fetchTasks(for: taskList.id, showCompleted: newValue)
                    }
                }

                Button(action: { showNewTask = true }) {
                    Image(systemName: "plus")
                }
                .help("新建任务")

                Button(action: {
                    Task { await api.fetchTasks(for: taskList.id, showCompleted: showCompleted) }
                }) {
                    Image(systemName: "arrow.clockwise")
                }
                .help("刷新")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            Divider()

            // Task list
            let tasks = api.tasksForList(taskList.id)
            if tasks.isEmpty {
                VStack(spacing: 12) {
                    Spacer()
                    Image(systemName: "checkmark.seal")
                        .font(.system(size: 40))
                        .foregroundColor(.secondary.opacity(0.5))
                    Text("没有待完成的任务")
                        .font(.headline)
                        .foregroundColor(.secondary)
                    Text("点击右上角 + 创建新任务")
                        .font(.caption)
                        .foregroundColor(.secondary.opacity(0.7))
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(tasks) { task in
                            TaskRowView(
                                task: task,
                                onToggle: {
                                    Task {
                                        if task.isCompleted {
                                            _ = await api.updateTask(
                                                listId: taskList.id,
                                                taskId: task.id,
                                                status: "needsAction"
                                            )
                                        } else {
                                            _ = await api.completeTask(
                                                listId: taskList.id,
                                                taskId: task.id
                                            )
                                        }
                                    }
                                },
                                onSelect: {
                                    selectedTask = task
                                }
                            )
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                }
            }
        }
        .sheet(isPresented: $showNewTask) {
            NewTaskView(listId: taskList.id, api: api)
        }
        .sheet(item: $selectedTask) { task in
            TaskDetailView(task: task, listId: taskList.id, api: api)
        }
    }
}
