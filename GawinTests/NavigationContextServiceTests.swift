import XCTest
@testable import Gawin

@MainActor
final class NavigationContextServiceTests: XCTestCase {
    private var service: NavigationContextService!

    override func setUp() {
        service = NavigationContextService()
    }

    override func tearDown() {
        service = nil
    }

    func test_initialState_currentProjectIsNil() {
        XCTAssertNil(service.currentProject)
    }

    func test_setCurrentProject_storesProject() {
        let project = Project(name: "Work", colorHex: "#3D6B5E", icon: "briefcase")
        service.currentProject = project
        XCTAssertIdentical(service.currentProject, project)
    }

    func test_clearCurrentProject_setsNil() {
        let project = Project(name: "Work", colorHex: "#3D6B5E", icon: "briefcase")
        service.currentProject = project
        service.currentProject = nil
        XCTAssertNil(service.currentProject)
    }
}
