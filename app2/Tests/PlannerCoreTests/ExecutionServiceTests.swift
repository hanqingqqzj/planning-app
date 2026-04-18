import Foundation
import PlannerCore
import XCTest

final class ExecutionServiceTests: XCTestCase {
    func testStartFinishDurationIsCorrect() {
        let service = ExecutionService()
        let instanceID = UUID()

        var log = service.start(instanceId: instanceID, at: makeDate(hour: 9))
        log = service.finish(log, at: makeDate(hour: 10, minute: 30), qualityScore: 8)

        XCTAssertEqual(log.actualDurationMinutes(), 90)
        XCTAssertEqual(log.qualityScore, 8)
    }

    func testPauseResumeSegmentsAreSubtracted() {
        let service = ExecutionService()
        let instanceID = UUID()

        var log = service.start(instanceId: instanceID, at: makeDate(hour: 9))
        log = service.pause(log, at: makeDate(hour: 9, minute: 30))
        log = service.resume(log, at: makeDate(hour: 9, minute: 45))
        log = service.finish(log, at: makeDate(hour: 10, minute: 30), qualityScore: nil)

        XCTAssertEqual(log.actualDurationMinutes(), 75)
    }
}
