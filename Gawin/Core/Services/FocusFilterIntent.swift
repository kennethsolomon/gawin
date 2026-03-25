import AppIntents

struct GawinFocusFilter: SetFocusFilterIntent {
    static var title: LocalizedStringResource = "Set Gawin Focus"
    static var description: IntentDescription = "Filter which projects appear in Gawin during this Focus"

    @Parameter(title: "Show only these projects")
    var projectNames: [String]?

    var displayRepresentation: DisplayRepresentation {
        if let names = projectNames, !names.isEmpty {
            return DisplayRepresentation(stringLiteral: "Showing: \(names.joined(separator: ", "))")
        }
        return DisplayRepresentation(stringLiteral: "Showing all projects")
    }

    func perform() async throws -> some IntentResult {
        if let names = projectNames, !names.isEmpty {
            FocusFilterState.shared.activeProjectNames = Set(names)
        } else {
            FocusFilterState.shared.activeProjectNames = nil
        }
        return .result()
    }
}

@Observable
final class FocusFilterState {
    static let shared = FocusFilterState()
    var activeProjectNames: Set<String>?

    private init() {}

    func isProjectVisible(_ projectName: String) -> Bool {
        guard let active = activeProjectNames else { return true }
        return active.contains(projectName)
    }

    func filterTasks(_ tasks: [GawinTask]) -> [GawinTask] {
        guard let active = activeProjectNames else { return tasks }
        return tasks.filter { task in
            if let project = task.project {
                return active.contains(project.name)
            }
            return true // Always show inbox tasks
        }
    }
}
