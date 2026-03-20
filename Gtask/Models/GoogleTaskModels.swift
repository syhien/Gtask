//
//  GoogleTaskModels.swift
//  Gtask
//

import Foundation

// MARK: - Task List Models

struct TaskListsResponse: Codable {
    let kind: String?
    let etag: String?
    let items: [TaskList]?
}

struct TaskList: Codable, Identifiable, Hashable {
    let id: String
    let kind: String?
    let etag: String?
    let title: String
    let updated: String?
    let selfLink: String?

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    static func == (lhs: TaskList, rhs: TaskList) -> Bool {
        lhs.id == rhs.id
    }
}

// MARK: - Task Models

struct TasksResponse: Codable {
    let kind: String?
    let etag: String?
    let items: [GoogleTask]?
    let nextPageToken: String?
}

struct GoogleTask: Codable, Identifiable, Hashable {
    let id: String
    let kind: String?
    let etag: String?
    var title: String
    var updated: String?
    let selfLink: String?
    let parent: String?
    let position: String?
    var notes: String?
    var status: String? // "needsAction" or "completed"
    var due: String?
    var completed: String?
    let deleted: Bool?
    let hidden: Bool?
    var links: [TaskLink]?

    var isCompleted: Bool {
        status == "completed"
    }

    var dueDate: Date? {
        guard let due = due else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: due) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: due)
    }

    /// 是否带有具体时间（非 00:00 UTC）
    var hasSpecificTime: Bool {
        guard let date = dueDate else { return false }
        let comps = Calendar.current.dateComponents(in: TimeZone(identifier: "UTC")!, from: date)
        return (comps.hour ?? 0) != 0 || (comps.minute ?? 0) != 0
    }

    var formattedDueDate: String? {
        guard let date = dueDate else { return nil }
        return SmartDateFormatter.format(date: date, hasTime: hasSpecificTime)
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    static func == (lhs: GoogleTask, rhs: GoogleTask) -> Bool {
        lhs.id == rhs.id && lhs.title == rhs.title && lhs.status == rhs.status && lhs.notes == rhs.notes && lhs.due == rhs.due
    }
}

struct TaskLink: Codable, Hashable {
    let type: String?
    let description: String?
    let link: String?
}

// MARK: - Task Update Request

struct TaskUpdateBody: Codable {
    var title: String?
    var notes: String?
    var status: String?
    var due: String?
    var completed: String?
}

// MARK: - Token Models

struct OAuthTokenResponse: Codable {
    let access_token: String
    let expires_in: Int
    let refresh_token: String?
    let scope: String?
    let token_type: String?
}

struct StoredCredentials: Codable {
    var accessToken: String
    var refreshToken: String?
    var expiresAt: Date
}
