//
//  TaskRowView.swift
//  Gtask
//

import SwiftUI

struct TaskRowView: View {
    let task: GoogleTask
    let onToggle: () -> Void
    let onSelect: () -> Void

    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 10) {
            // Completion toggle
            Button(action: onToggle) {
                Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18))
                    .foregroundColor(task.isCompleted ? .green : .secondary)
            }
            .buttonStyle(.plain)

            // Task content
            VStack(alignment: .leading, spacing: 3) {
                Text(task.title.isEmpty ? "（无标题）" : task.title)
                    .font(.body)
                    .strikethrough(task.isCompleted, color: .secondary)
                    .foregroundColor(task.isCompleted ? .secondary : .primary)
                    .lineLimit(2)

                HStack(spacing: 8) {
                    if let notes = task.notes, !notes.isEmpty {
                        HStack(spacing: 2) {
                            Image(systemName: "note.text")
                                .font(.caption2)
                            Text(notes)
                                .lineLimit(1)
                        }
                        .font(.caption)
                        .foregroundColor(.secondary)
                    }

                    if let dueDate = task.formattedDueDate {
                        HStack(spacing: 2) {
                            Image(systemName: "calendar")
                                .font(.caption2)
                            Text(dueDate)
                        }
                        .font(.caption)
                        .foregroundColor(isOverdue ? .red : .secondary)
                    }
                }
            }

            Spacer()

            // Chevron on hover
            if isHovering {
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .background(isHovering ? Color.primary.opacity(0.04) : Color.clear)
        .cornerRadius(6)
        .contentShape(Rectangle())
        .onHover { hovering in
            isHovering = hovering
        }
        .onTapGesture { onSelect() }
    }

    private var isOverdue: Bool {
        guard let dueDate = task.dueDate else { return false }
        let startOfToday = Calendar.current.startOfDay(for: Date())
        return dueDate < startOfToday && !task.isCompleted
    }
}
