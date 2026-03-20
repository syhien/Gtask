//
//  NewTaskView.swift
//  Gtask
//

import SwiftUI

struct NewTaskView: View {
    let listId: String
    @ObservedObject var api: GoogleTasksAPI
    @Environment(\.dismiss) private var dismiss

    @State private var title: String = ""
    @State private var notes: String = ""
    @State private var hasDueDate: Bool = false
    @State private var dueDate: Date = Date()
    @State private var isCreating = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Header
            HStack {
                Text("新建任务")
                    .font(.headline)
                Spacer()
                Button("取消") { dismiss() }
                    .keyboardShortcut(.escape)
                Button("创建") { createTask() }
                    .keyboardShortcut(.return)
                    .buttonStyle(.borderedProminent)
                    .disabled(isCreating || title.trimmingCharacters(in: .whitespaces).isEmpty)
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
                }
                .padding()
            }
        }
        .frame(width: 380, height: 360)
    }

    private func createTask() {
        isCreating = true
        Task {
            let due: Date? = hasDueDate ? dueDate : nil
            _ = await api.createTask(
                listId: listId,
                title: title.trimmingCharacters(in: .whitespaces),
                notes: notes.isEmpty ? nil : notes,
                due: due
            )
            isCreating = false
            dismiss()
        }
    }
}
