//
//  GoogleTasksAPI.swift
//  Gtask
//

import Foundation

@MainActor
class GoogleTasksAPI: ObservableObject {
    private let baseURL = "https://www.googleapis.com/tasks/v1"
    private let authManager: AuthManager

    @Published var taskLists: [TaskList] = []
    @Published var tasks: [String: [GoogleTask]] = [:] // keyed by taskListId
    @Published var isLoading = false
    @Published var errorMessage: String?

    init(authManager: AuthManager) {
        self.authManager = authManager
    }

    // MARK: - Task Lists

    func fetchTaskLists() async {
        isLoading = true
        errorMessage = nil

        guard let token = await authManager.ensureValidToken() else {
            errorMessage = "未登录"
            isLoading = false
            return
        }

        do {
            let url = URL(string: "\(baseURL)/users/@me/lists")!
            var request = URLRequest(url: url)
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

            let (data, response) = try await URLSession.shared.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
                errorMessage = "获取任务列表失败"
                isLoading = false
                return
            }

            let decoded = try JSONDecoder().decode(TaskListsResponse.self, from: data)
            self.taskLists = decoded.items ?? []

            // Fetch tasks for each list
            for list in self.taskLists {
                await fetchTasks(for: list.id)
            }

            isLoading = false
        } catch {
            errorMessage = "网络错误: \(error.localizedDescription)"
            isLoading = false
        }
    }

    // MARK: - Tasks

    func fetchTasks(for listId: String, showCompleted: Bool = false) async {
        guard let token = await authManager.ensureValidToken() else { return }

        do {
            var components = URLComponents(string: "\(baseURL)/lists/\(listId)/tasks")!
            components.queryItems = [
                URLQueryItem(name: "showCompleted", value: showCompleted ? "true" : "false"),
                URLQueryItem(name: "showHidden", value: "false"),
                URLQueryItem(name: "maxResults", value: "100"),
            ]

            var request = URLRequest(url: components.url!)
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

            let (data, response) = try await URLSession.shared.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else { return }

            let decoded = try JSONDecoder().decode(TasksResponse.self, from: data)
            self.tasks[listId] = decoded.items ?? []
        } catch {
            print("Error fetching tasks: \(error)")
        }
    }

    func createTask(listId: String, title: String, notes: String? = nil, due: Date? = nil) async -> GoogleTask? {
        guard let token = await authManager.ensureValidToken() else { return nil }

        do {
            let url = URL(string: "\(baseURL)/lists/\(listId)/tasks")!
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")

            var body: [String: Any] = ["title": title]
            if let notes = notes { body["notes"] = notes }
            if let due = due {
                let formatter = ISO8601DateFormatter()
                body["due"] = formatter.string(from: due)
            }

            request.httpBody = try JSONSerialization.data(withJSONObject: body)

            let (data, response) = try await URLSession.shared.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
                return nil
            }

            let task = try JSONDecoder().decode(GoogleTask.self, from: data)

            if self.tasks[listId] != nil {
                self.tasks[listId]?.insert(task, at: 0)
            } else {
                self.tasks[listId] = [task]
            }

            return task
        } catch {
            print("Error creating task: \(error)")
            return nil
        }
    }

    func updateTask(listId: String, taskId: String, title: String? = nil, notes: String? = nil, status: String? = nil, due: Date? = nil) async -> Bool {
        guard let token = await authManager.ensureValidToken() else { return false }

        do {
            let url = URL(string: "\(baseURL)/lists/\(listId)/tasks/\(taskId)")!
            var request = URLRequest(url: url)
            request.httpMethod = "PATCH"
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")

            var body: [String: Any] = [:]
            if let title = title { body["title"] = title }
            if let notes = notes { body["notes"] = notes }
            if let status = status {
                body["status"] = status
                if status == "completed" {
                    let formatter = ISO8601DateFormatter()
                    body["completed"] = formatter.string(from: Date())
                }
            }
            if let due = due {
                let formatter = ISO8601DateFormatter()
                body["due"] = formatter.string(from: due)
            }

            request.httpBody = try JSONSerialization.data(withJSONObject: body)

            let (data, response) = try await URLSession.shared.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
                return false
            }

            let updatedTask = try JSONDecoder().decode(GoogleTask.self, from: data)

            // Update local state
            if let index = self.tasks[listId]?.firstIndex(where: { $0.id == taskId }) {
                if updatedTask.isCompleted {
                    self.tasks[listId]?.remove(at: index)
                } else {
                    self.tasks[listId]?[index] = updatedTask
                }
            }

            return true
        } catch {
            print("Error updating task: \(error)")
            return false
        }
    }

    func completeTask(listId: String, taskId: String) async -> Bool {
        return await updateTask(listId: listId, taskId: taskId, status: "completed")
    }

    func deleteTask(listId: String, taskId: String) async -> Bool {
        guard let token = await authManager.ensureValidToken() else { return false }

        do {
            let url = URL(string: "\(baseURL)/lists/\(listId)/tasks/\(taskId)")!
            var request = URLRequest(url: url)
            request.httpMethod = "DELETE"
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

            let (_, response) = try await URLSession.shared.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse,
                  httpResponse.statusCode == 200 || httpResponse.statusCode == 204 else {
                return false
            }

            self.tasks[listId]?.removeAll { $0.id == taskId }
            return true
        } catch {
            print("Error deleting task: \(error)")
            return false
        }
    }

    func tasksForList(_ listId: String) -> [GoogleTask] {
        tasks[listId] ?? []
    }
}
