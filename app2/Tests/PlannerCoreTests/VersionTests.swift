import PlannerCore
import XCTest

final class VersionTests: XCTestCase {
    func testVersionNotEmpty() {
        XCTAssertFalse(PlannerCoreVersion.current.isEmpty)
    }
}
