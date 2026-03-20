//
//  TaskDetailView.swift
//  Gtask
//

import SwiftUI

struct TaskDetailView: View {
    let task: GoogleTask
    let listId: String
    @ObservedObject var api: GoogleTasksAPI
    @Environment(\.dismiss) private var dismiss

    @State private var title: String = ""
    @State private var notes: String = ""
    @State private var hasDueDate: Bool = false
    @State private var dueDate: Date = Date()
    @State private var isSaving = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack {
                Text("编辑任务")
                    .font(.headline)
                Spacer()
                Button("取消") { dismiss() }
                    .keyboardShortcut(.escape)
                Button("保存") { saveTask() }
                    .keyboardShortcut(.return)
                    .buttonStyle(.borderedProminent)
                    .disabled(isSaving || title.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding()

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Title
                    VStack(alignment: .leading, spacing: 4) {
                        Text("标题")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        TextField("任务标题", text: $title)
                            .textFieldStyle(.roundedBorder)
                            .font(.body)
                    }

                    // Notes
                    VStack(alignment: .leading, spacing: 4) {
                        Text("备注")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        TextEditor(text: $notes)
                            .font(.body)
                            .frame(minHeight: 80, maxHeight: 200)
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(Color.secondary.opacity(0.3), lineWidth: 1)
                            )
                    }

                    // Due Date
                    VStack(alignment: .leading, spacing: 4) {
                        Toggle(isOn: $hasDueDate) {
                            Text("截止日期")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }

                        if hasDueDate {
                            DatePicker("", selection: $dueDate, displayedComponents: .date)
                                .datePickerStyle(.field)
                                .labelsHidden()
                        }
                    }

                    // Status
                    HStack {
                        Text("状态")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        Spacer()
                        HStack(spacing: 4) {
                            Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                                .foregroundColor(task.isCompleted ? .green : .orange)
                            Text(task.isCompleted ? "已完成" : "待完成")
                                .font(.caption)
                        }
                    }

                    // Delete
                    Divider()

                    Button(role: .destructive) {
                        deleteTask()
                    } label: {
                        HStack {
                            Image(systemName: "trash")
                            Text("删除任务")
                        }
                    }
                }
                .padding()
            }
        }
        .frame(width: 380, height: 420)
        .onAppear {
            title = task.title
            notes = task.notes ?? ""
            if let due = task.dueDate {
                hasDueDate = true
                dueDate = due
            }
        }
    }

    private func saveTask() {
        isSaving = true
        Task {
            let newDue: Date? = hasDueDate ? dueDate : nil
            let success = await api.updateTask(
                listId: listId,
                taskId: task.id,
                title: title.trimmingCharacters(in: .whitespaces),
                notes: notes,
                due: newDue
            )
            isSaving = false
            if success {
                dismiss()
            }
        }
    }

    private func deleteTask() {
        Task {
            let success = await api.deleteTask(listId: listId, taskId: task.id)
            if success {
                dismiss()
            }
        }
    }
}
