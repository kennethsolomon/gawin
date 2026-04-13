import Foundation

@Observable
@MainActor
final class UndoToastManager {
    enum ActionType: Equatable {
        case completed
        case deleted
        case deletedProject
    }

    private var dismissTask: Task<Void, Never>?
    private var onUndo: (() -> Void)?

    var isShowing: Bool = false
    var actionType: ActionType?
    var taskTitle: String = ""

    var message: String {
        switch actionType {
        case .completed: "Task completed"
        case .deleted: "Task deleted"
        case .deletedProject: "Project deleted"
        case nil: ""
        }
    }

    func show(type: ActionType, taskTitle: String, onUndo: @escaping () -> Void) {
        dismissTask?.cancel()
        self.onUndo = onUndo
        self.actionType = type
        self.taskTitle = taskTitle
        isShowing = true
        dismissTask = Task {
            do {
                try await Task.sleep(for: .seconds(3))
            } catch {
                return // cancelled by a subsequent show() or triggerUndo()
            }
            dismiss()
        }
    }

    func triggerUndo() {
        dismissTask?.cancel()
        dismissTask = nil
        let closure = onUndo
        onUndo = nil
        actionType = nil
        taskTitle = ""
        isShowing = false
        closure?()
    }

    func dismiss() {
        dismissTask = nil
        onUndo = nil
        actionType = nil
        taskTitle = ""
        isShowing = false
    }
}
