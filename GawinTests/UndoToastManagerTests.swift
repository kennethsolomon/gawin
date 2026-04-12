import XCTest
@testable import Gawin

@MainActor
final class UndoToastManagerTests: XCTestCase {
    private var manager: UndoToastManager!

    override func setUp() {
        manager = UndoToastManager()
    }

    override func tearDown() {
        manager = nil
    }

    // MARK: - show()

    func test_showCompleted_setsIsShowingTrue() {
        manager.show(type: .completed, taskTitle: "Buy milk") { }
        XCTAssertTrue(manager.isShowing)
    }

    func test_showDeleted_setsIsShowingTrue() {
        manager.show(type: .deleted, taskTitle: "Buy milk") { }
        XCTAssertTrue(manager.isShowing)
    }

    func test_showCompleted_setsCorrectMessage() {
        manager.show(type: .completed, taskTitle: "Buy milk") { }
        XCTAssertEqual(manager.message, "Task completed")
    }

    func test_showDeleted_setsCorrectMessage() {
        manager.show(type: .deleted, taskTitle: "Buy milk") { }
        XCTAssertEqual(manager.message, "Task deleted")
    }

    func test_showStoresTaskTitle() {
        manager.show(type: .completed, taskTitle: "Call dentist") { }
        XCTAssertEqual(manager.taskTitle, "Call dentist")
    }

    func test_secondShow_replacesPreviousAction() {
        manager.show(type: .completed, taskTitle: "First") { }
        manager.show(type: .deleted, taskTitle: "Second") { }
        XCTAssertEqual(manager.taskTitle, "Second")
        XCTAssertEqual(manager.actionType, .deleted)
        XCTAssertTrue(manager.isShowing)
    }

    // MARK: - triggerUndo()

    func test_triggerUndo_callsUndoClosure() {
        var callCount = 0
        manager.show(type: .completed, taskTitle: "Test") { callCount += 1 }
        manager.triggerUndo()
        XCTAssertEqual(callCount, 1)
    }

    func test_triggerUndo_setsIsShowingFalse() {
        manager.show(type: .completed, taskTitle: "Test") { }
        manager.triggerUndo()
        XCTAssertFalse(manager.isShowing)
    }

    func test_triggerUndo_clearsActionType() {
        manager.show(type: .deleted, taskTitle: "Test") { }
        manager.triggerUndo()
        XCTAssertNil(manager.actionType)
    }

    func test_triggerUndo_doesNotCallClosureTwice() {
        var callCount = 0
        manager.show(type: .completed, taskTitle: "Test") { callCount += 1 }
        manager.triggerUndo()
        manager.triggerUndo() // second call should be a no-op
        XCTAssertEqual(callCount, 1)
    }

    // MARK: - dismiss()

    func test_dismiss_setsIsShowingFalse() {
        manager.show(type: .completed, taskTitle: "Test") { }
        manager.dismiss()
        XCTAssertFalse(manager.isShowing)
    }

    func test_dismiss_doesNotCallUndoClosure() {
        var called = false
        manager.show(type: .completed, taskTitle: "Test") { called = true }
        manager.dismiss()
        XCTAssertFalse(called)
    }

    func test_dismiss_clearsActionType() {
        manager.show(type: .deleted, taskTitle: "Test") { }
        manager.dismiss()
        XCTAssertNil(manager.actionType)
    }

    // MARK: - Timer

    func test_timerDismissesAfter3Seconds() async throws {
        manager.show(type: .completed, taskTitle: "Test") { }
        XCTAssertTrue(manager.isShowing)
        try await Task.sleep(for: .seconds(3.5))
        XCTAssertFalse(manager.isShowing)
        XCTAssertNil(manager.actionType)
    }

    func test_secondShow_cancelsPreviousTimer() async throws {
        manager.show(type: .completed, taskTitle: "First") { }
        // Immediately replace with a second show
        try await Task.sleep(for: .seconds(2.5))
        manager.show(type: .deleted, taskTitle: "Second") { }
        // At this point the first timer would have fired (3s total) but was replaced
        // The new 3s window starts now — toast should still be showing
        try await Task.sleep(for: .seconds(0.5))
        XCTAssertTrue(manager.isShowing, "Toast should still be showing — second timer restarted")
    }
}
