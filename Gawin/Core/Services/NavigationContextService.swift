import Foundation
import Observation

@Observable
@MainActor
final class NavigationContextService {
    var currentProject: Project?

    init(currentProject: Project? = nil) {
        self.currentProject = currentProject
    }
}
