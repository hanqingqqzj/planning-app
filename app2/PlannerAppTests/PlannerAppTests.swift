import XCTest
@testable import PlannerApp

@MainActor
final class TodayViewModelTests: XCTestCase {
    func testMarkExportedMarksIDAsExported() {
        let viewModel = TodayViewModel()
        let instanceID = UUID()

        XCTAssertFalse(viewModel.isExported(instanceId: instanceID))
        viewModel.markExported(instanceId: instanceID)
        XCTAssertTrue(viewModel.isExported(instanceId: instanceID))
    }

    func testMarkExportedSameIDTwiceDoesNotDuplicate() {
        let viewModel = TodayViewModel()
        let instanceID = UUID()

        viewModel.markExported(instanceId: instanceID)
        viewModel.markExported(instanceId: instanceID)

        XCTAssertEqual(viewModel.exportedInstanceIDs.count, 1)
    }
}

#if canImport(EventKitUI)
import EventKitUI

@MainActor
final class EKEventEditControllerWrapperCoordinatorTests: XCTestCase {
    private final class DismissTrackingEventEditViewController: EKEventEditViewController {
        private(set) var dismissCallCount = 0

        override func dismiss(animated flag: Bool, completion: (() -> Void)? = nil) {
            dismissCallCount += 1
            completion?()
        }
    }

    func testSavedActionInvokesOnSaveAndDismisses() {
        var saveCallCount = 0
        var cancelCallCount = 0
        let coordinator = EKEventEditControllerWrapper.Coordinator(
            onSave: { saveCallCount += 1 },
            onCancel: { cancelCallCount += 1 }
        )
        let controller = DismissTrackingEventEditViewController()

        coordinator.eventEditViewController(controller, didCompleteWith: .saved)

        XCTAssertEqual(saveCallCount, 1)
        XCTAssertEqual(cancelCallCount, 0)
        XCTAssertEqual(controller.dismissCallCount, 1)
    }

    func testCanceledActionInvokesOnCancelAndDismisses() {
        var saveCallCount = 0
        var cancelCallCount = 0
        let coordinator = EKEventEditControllerWrapper.Coordinator(
            onSave: { saveCallCount += 1 },
            onCancel: { cancelCallCount += 1 }
        )
        let controller = DismissTrackingEventEditViewController()

        coordinator.eventEditViewController(controller, didCompleteWith: .canceled)

        XCTAssertEqual(saveCallCount, 0)
        XCTAssertEqual(cancelCallCount, 1)
        XCTAssertEqual(controller.dismissCallCount, 1)
    }

    func testDeletedActionInvokesOnCancelAndDismisses() {
        var saveCallCount = 0
        var cancelCallCount = 0
        let coordinator = EKEventEditControllerWrapper.Coordinator(
            onSave: { saveCallCount += 1 },
            onCancel: { cancelCallCount += 1 }
        )
        let controller = DismissTrackingEventEditViewController()

        coordinator.eventEditViewController(controller, didCompleteWith: .deleted)

        XCTAssertEqual(saveCallCount, 0)
        XCTAssertEqual(cancelCallCount, 1)
        XCTAssertEqual(controller.dismissCallCount, 1)
    }
}
#endif
