//
//  GtaskWidget.swift
//  GtaskWidget
//

import WidgetKit
import SwiftUI
import AppIntents
import Security

// MARK: - Keychain Helper (shared with main app)

enum WidgetKeychainHelper {
    static let keychainService = "com.syhien.Gtask"
    static let keychainAccount = "google-oauth-credentials"
    // 必须与主应用 AuthManager.keychainAccessGroup 一致
    static let keychainAccessGroup = "7FG9WH6PBP.syhien.Gtask.shared"

    static let sharedGroupID = "7FG9WH6PBP.com.syhien.Gtask"

    static func loadCredentials() -> StoredCreds? {
        // 1. Try Keychain First
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecAttrAccessGroup as String: keychainAccessGroup,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)

        if status == errSecSuccess,
           let data = result as? Data,
           let creds = try? JSONDecoder().decode(StoredCreds.self, from: data) {
            return creds
        }

        // 2. Try Shared Container (Fallback)
        if let sharedURL = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: sharedGroupID) {
            let fileURL = sharedURL.appendingPathComponent("shared_creds.json")
            if let data = try? Data(contentsOf: fileURL),
               let creds = try? JSONDecoder().decode(StoredCreds.self, from: data) {
                return creds
            }
        }
        
        return nil
    }
}

struct StoredCreds: Codable {
    let accessToken: String
    let refreshToken: String?
    let expiresAt: Date
}

// MARK: - API Helper

enum WidgetAPI {
    static let clientID = OAuthSecrets.clientID
    static let clientSecret = OAuthSecrets.clientSecret

    /// Ensure we have a valid token, refreshing if needed
    static func getValidToken() async -> String? {
        guard let creds = WidgetKeychainHelper.loadCredentials() else { return nil }

        if creds.expiresAt > Date().addingTimeInterval(60) {
            return creds.accessToken
        }

        // Token expired, try refresh
        guard let refreshToken = creds.refreshToken else { return nil }
        return try? await refreshAccessToken(refreshToken)
    }

    static func refreshAccessToken(_ refreshToken: String) async throws -> String {
        guard let url = URL(string: "https://oauth2.googleapis.com/token") else {
            throw URLError(.badURL)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let body = "client_id=\(clientID)&client_secret=\(clientSecret)&refresh_token=\(refreshToken)&grant_type=refresh_token"
        request.httpBody = body.data(using: .utf8)

        let (data, _) = try await URLSession.shared.data(for: request)
        let response = try JSONDecoder().decode(TokenRefreshResponse.self, from: data)
        return response.access_token
    }

    /// Fetch task lists
    static func fetchTaskLists(token: String) async -> [WidgetTaskList] {
        guard let url = URL(string: "https://www.googleapis.com/tasks/v1/users/@me/lists") else { return [] }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let response = try? JSONDecoder().decode(TaskListsResp.self, from: data) else {
            return []
        }
        return response.items ?? []
    }

    /// Fetch tasks for a list (uncompleted only)
    static func fetchTasks(token: String, listId: String) async -> [WidgetGoogleTask] {
        var components = URLComponents(string: "https://www.googleapis.com/tasks/v1/lists/\(listId)/tasks")!
        components.queryItems = [
            URLQueryItem(name: "showCompleted", value: "false"),
            URLQueryItem(name: "showHidden", value: "false"),
            URLQueryItem(name: "maxResults", value: "20"),
        ]
        guard let url = components.url else { return [] }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let response = try? JSONDecoder().decode(TasksResp.self, from: data) else {
            return []
        }
        return (response.items ?? []).filter { !$0.title.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    /// Complete a task
    static func completeTask(token: String, listId: String, taskId: String) async -> Bool {
        let urlString = "https://www.googleapis.com/tasks/v1/lists/\(listId)/tasks/\(taskId)"
        guard let url = URL(string: urlString) else { return false }

        var request = URLRequest(url: url)
        request.httpMethod = "PATCH"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let formatter = ISO8601DateFormatter()
        let body: [String: String] = [
            "status": "completed",
            "completed": formatter.string(from: Date())
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        guard let (_, response) = try? await URLSession.shared.data(for: request),
              let httpResponse = response as? HTTPURLResponse else {
            return false
        }
        return httpResponse.statusCode == 200
    }
}

// MARK: - API Response Models

struct TokenRefreshResponse: Codable {
    let access_token: String
    let expires_in: Int
}

struct TaskListsResp: Codable {
    let items: [WidgetTaskList]?
}

struct WidgetTaskList: Codable {
    let id: String
    let title: String
}

struct TasksResp: Codable {
    let items: [WidgetGoogleTask]?
}

struct WidgetGoogleTask: Codable {
    let id: String
    let title: String
    let notes: String?
    let status: String?
    let due: String?
}

// MARK: - Widget Task model

struct WidgetTask: Identifiable {
    let id: String
    let title: String
    let notes: String?
    let due: String?
    let isCompleted: Bool

    private var dueDate: Date? {
        guard let due = due else { return nil }
        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = isoFormatter.date(from: due) { return date }
        isoFormatter.formatOptions = [.withInternetDateTime]
        return isoFormatter.date(from: due)
    }

    /// 是否带有具体时间（非 00:00 UTC）
    private var hasSpecificTime: Bool {
        guard let date = dueDate else { return false }
        let comps = Calendar.current.dateComponents(in: TimeZone(identifier: "UTC")!, from: date)
        return (comps.hour ?? 0) != 0 || (comps.minute ?? 0) != 0
    }

    var formattedDue: String? {
        guard let date = dueDate else { return nil }
        return WidgetSmartDateFormatter.format(date: date, hasTime: hasSpecificTime)
    }

    var isOverdue: Bool {
        guard let d = dueDate else { return false }
        return d < Calendar.current.startOfDay(for: Date())
    }
}

// MARK: - Smart Date Formatter (Widget 内置版本)

enum WidgetSmartDateFormatter {
    static func format(date: Date, hasTime: Bool) -> String {
        let calendar = Calendar.current
        let now = Date()
        let startOfToday = calendar.startOfDay(for: now)
        let timeString = hasTime ? " \(formatTime(date))" : ""

        if calendar.isDateInToday(date) { return "今天" + timeString }
        if calendar.isDateInTomorrow(date) { return "明天" + timeString }
        if calendar.isDateInYesterday(date) { return "昨天" + timeString }

        let dayDiff = calendar.dateComponents([.day], from: startOfToday, to: calendar.startOfDay(for: date)).day ?? 0

        // 未来 2~6 天：显示周几
        if dayDiff > 1 && dayDiff <= 6 {
            return weekdayName(date) + timeString
        }

        // 同年
        if calendar.component(.year, from: date) == calendar.component(.year, from: now) {
            return formatMonthDay(date) + timeString
        }

        // 跨年
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy/M/d"
        return formatter.string(from: date) + timeString
    }

    private static func formatMonthDay(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "M/d"
        return formatter.string(from: date)
    }

    private static func formatTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    private static func weekdayName(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "EEE"
        return formatter.string(from: date)
    }
}

// MARK: - Timeline Entry

struct GtaskEntry: TimelineEntry {
    let date: Date
    let tasks: [WidgetTask]
    let listTitle: String
    let listId: String
    let isLoggedIn: Bool

    static let sampleTasks: [WidgetTask] = [
        WidgetTask(id: "1", title: "完成项目报告", notes: "Q4 总结", due: nil, isCompleted: false),
        WidgetTask(id: "2", title: "回复邮件", notes: nil, due: nil, isCompleted: false),
        WidgetTask(id: "3", title: "预订会议室", notes: nil, due: nil, isCompleted: false),
    ]
}

// MARK: - Timeline Provider

struct GtaskTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> GtaskEntry {
        GtaskEntry(date: Date(), tasks: GtaskEntry.sampleTasks, listTitle: "My Tasks", listId: "", isLoggedIn: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (GtaskEntry) -> Void) {
        if context.isPreview {
            completion(GtaskEntry(date: Date(), tasks: GtaskEntry.sampleTasks, listTitle: "My Tasks", listId: "", isLoggedIn: true))
            return
        }
        Task {
            let entry = await fetchEntry()
            completion(entry)
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<GtaskEntry>) -> Void) {
        Task {
            let entry = await fetchEntry()
            // Refresh every 15 minutes
            let nextUpdate = Calendar.current.date(byAdding: .minute, value: 15, to: Date())!
            let timeline = Timeline(entries: [entry], policy: .after(nextUpdate))
            completion(timeline)
        }
    }

    private func fetchEntry() async -> GtaskEntry {
        // Get token from Keychain
        guard let token = await WidgetAPI.getValidToken() else {
            return GtaskEntry(date: Date(), tasks: [], listTitle: "Google Tasks", listId: "", isLoggedIn: false)
        }

        // Fetch first task list
        let lists = await WidgetAPI.fetchTaskLists(token: token)
        guard let firstList = lists.first else {
            return GtaskEntry(date: Date(), tasks: [], listTitle: "Google Tasks", listId: "", isLoggedIn: true)
        }

        // Fetch tasks
        let googleTasks = await WidgetAPI.fetchTasks(token: token, listId: firstList.id)
        let tasks = googleTasks.map {
            WidgetTask(id: $0.id, title: $0.title, notes: $0.notes, due: $0.due, isCompleted: $0.status == "completed")
        }

        return GtaskEntry(date: Date(), tasks: tasks, listTitle: firstList.title, listId: firstList.id, isLoggedIn: true)
    }
}

// MARK: - Complete Task Intent

struct CompleteTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "完成任务"
    static var description = IntentDescription("将任务标记为完成")

    @Parameter(title: "Task ID")
    var taskId: String

    @Parameter(title: "List ID")
    var listId: String

    init() {}

    init(taskId: String, listId: String) {
        self.taskId = taskId
        self.listId = listId
    }

    func perform() async throws -> some IntentResult {
        guard let token = await WidgetAPI.getValidToken() else {
            return .result()
        }

        _ = await WidgetAPI.completeTask(token: token, listId: listId, taskId: taskId)
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

// MARK: - Widget Views

struct GtaskWidgetEntryView: View {
    var entry: GtaskTimelineProvider.Entry

    @Environment(\.widgetFamily) var family

    var body: some View {
        if !entry.isLoggedIn {
            notLoggedInView
        } else {
            switch family {
            case .systemSmall:
                smallWidget
            case .systemMedium:
                mediumWidget
            case .systemLarge:
                largeWidget
            default:
                mediumWidget
            }
        }
    }

    // MARK: - Not Logged In

    private var notLoggedInView: some View {
        VStack(spacing: 8) {
            Image(systemName: "person.crop.circle.badge.questionmark")
                .font(.title2)
                .foregroundColor(.secondary)
            Text("请先在 Gtask 中登录")
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
    }

    // MARK: - Small Widget

    private var smallWidget: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.blue)
                    .font(.caption)
                Text(entry.listTitle)
                    .font(.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }

            if entry.tasks.isEmpty {
                Spacer()
                HStack {
                    Spacer()
                    Text("全部完成!")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                }
                Spacer()
            } else {
                ForEach(entry.tasks.prefix(3)) { task in
                    HStack(spacing: 4) {
                        Image(systemName: "circle")
                            .font(.system(size: 8))
                            .foregroundColor(.secondary)
                        Text(task.title)
                            .font(.caption2)
                            .lineLimit(1)
                            .foregroundColor(task.isOverdue ? .red : .primary)
                    }
                }
                Spacer()
                if entry.tasks.count > 3 {
                    Text("还有 \(entry.tasks.count - 3) 项…")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(12)
    }

    // MARK: - Medium Widget

    private var mediumWidget: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.blue)
                Text(entry.listTitle)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                Spacer()
                Text("\(entry.tasks.count) 项")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            Divider()

            if entry.tasks.isEmpty {
                Spacer()
                HStack {
                    Spacer()
                    VStack(spacing: 4) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.title3)
                            .foregroundColor(.green)
                        Text("没有待办事项")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                }
                Spacer()
            } else {
                ForEach(entry.tasks.prefix(4)) { task in
                    widgetTaskRow(task: task)
                }

                if entry.tasks.count > 4 {
                    Text("还有 \(entry.tasks.count - 4) 项…")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .padding(.leading, 20)
                }
            }
        }
        .padding(12)
    }

    // MARK: - Large Widget

    private var largeWidget: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundColor(.blue)
                Text(entry.listTitle)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                Spacer()
                Text("\(entry.tasks.count) 项")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }

            Divider()

            if entry.tasks.isEmpty {
                Spacer()
                HStack {
                    Spacer()
                    VStack(spacing: 8) {
                        Image(systemName: "checkmark.seal.fill")
                            .font(.largeTitle)
                            .foregroundColor(.green)
                        Text("全部完成！")
                            .font(.headline)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                }
                Spacer()
            } else {
                ForEach(entry.tasks.prefix(8)) { task in
                    widgetTaskRow(task: task)
                }

                if entry.tasks.count > 8 {
                    Text("还有 \(entry.tasks.count - 8) 项…")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .padding(.leading, 20)
                }
            }

            Spacer()
        }
        .padding(12)
    }

    // MARK: - Task Row

    private func widgetTaskRow(task: WidgetTask) -> some View {
        HStack(spacing: 6) {
            Button(intent: CompleteTaskIntent(taskId: task.id, listId: entry.listId)) {
                Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 14))
                    .foregroundColor(task.isCompleted ? .green : .secondary)
            }
            .buttonStyle(.plain)

            Text(task.title.isEmpty ? "（无标题）" : task.title)
                .font(.caption)
                .lineLimit(1)
                .strikethrough(task.isCompleted)
                .foregroundColor(task.isCompleted ? .secondary : (task.isOverdue ? .red : .primary))

            Spacer()

            if let due = task.formattedDue {
                Text(due)
                    .font(.caption2)
                    .foregroundColor(task.isOverdue ? .red : .orange)
            }
        }
        .padding(.vertical, 1)
    }
}

// MARK: - Widget Configuration

struct GtaskWidget: Widget {
    let kind: String = "GtaskWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: GtaskTimelineProvider()) { entry in
            GtaskWidgetEntryView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Google Tasks")
        .description("在桌面上查看和完成 Google Tasks 任务")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - Preview

#Preview(as: .systemMedium) {
    GtaskWidget()
} timeline: {
    GtaskEntry(date: Date(), tasks: GtaskEntry.sampleTasks, listTitle: "My Tasks", listId: "sample", isLoggedIn: true)
    GtaskEntry(date: Date(), tasks: [], listTitle: "My Tasks", listId: "sample", isLoggedIn: true)
    GtaskEntry(date: Date(), tasks: [], listTitle: "", listId: "", isLoggedIn: false)
}
