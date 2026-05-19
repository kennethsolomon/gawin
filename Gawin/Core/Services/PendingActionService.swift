import Foundation

@MainActor
@Observable
final class PendingActionService {
    static let shared = PendingActionService()

    private(set) var pendingAddTask: Bool = false

    private init() {}

    func requestAddTask() {
        pendingAddTask = true
    }

    func consumePendingAddTask() -> Bool {
        let value = pendingAddTask
        pendingAddTask = false
        return value
    }

    func reset() {
        pendingAddTask = false
    }
}
