import SwiftUI

@Observable
@MainActor
final class UndoToastManager {
    enum ActionType: Equatable {
        case completed
        case deleted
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
        case nil: ""
        }
    }

    func show(type: ActionType, taskTitle: String, onUndo: @escaping () -> Void) {
        dismissTask?.cancel()
        self.onUndo = onUndo
        self.actionType = type
        self.taskTitle = taskTitle
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
            isShowing = true
        }
        dismissTask = Task {
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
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
        withAnimation(.easeOut(duration: 0.3)) {
            isShowing = false
        }
        closure?()
    }

    func dismiss() {
        dismissTask?.cancel()
        dismissTask = nil
        onUndo = nil
        actionType = nil
        taskTitle = ""
        withAnimation(.easeOut(duration: 0.3)) {
            isShowing = false
        }
    }
}
