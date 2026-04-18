import Foundation
import PlannerCore
import XCTest

final class AnalyticsTests: XCTestCase {
    func testCategoryPiePercentagesSumToHundredWithinTolerance() {
        let aggregator = AnalyticsAggregator()
        let categoryA = UUID()
        let categoryB = UUID()

        let taskA = Task(id: UUID(), title: "A", categoryId: categoryA, defaultEstimateMinutes: 60)
        let taskB = Task(id: UUID(), title: "B", categoryId: categoryB, defaultEstimateMinutes: 30)

        let logA = ExecutionLog(
            instanceId: UUID(),
            taskId: taskA.id,
            startedAt: makeDate(hour: 9),
            endedAt: makeDate(hour: 10)
        )
        let logB = ExecutionLog(
            instanceId: UUID(),
            taskId: taskB.id,
            startedAt: makeDate(hour: 10),
            endedAt: makeDate(hour: 10, minute: 30)
        )

        let slices = aggregator.categoryPie(logs: [logA, logB], tasks: [taskA, taskB])
        let percentageSum = slices.reduce(0.0) { $0 + $1.percentage }

        XCTAssertEqual(percentageSum, 100.0, accuracy: 0.0001)
    }

    func testDayBucketBoundaryFallsIntoCorrectBucket() {
        let aggregator = AnalyticsAggregator()
        let tz = TimeZone(secondsFromGMT: 0)!
        let day = makeDate(hour: 0, timeZone: tz)

        let log = ExecutionLog(
            instanceId: UUID(),
            startedAt: makeDate(hour: 9, minute: 0, timeZone: tz),
            endedAt: makeDate(hour: 9, minute: 15, timeZone: tz)
        )

        let buckets = aggregator.dayBuckets15m(logs: [log], day: day, timeZone: tz)

        XCTAssertEqual(buckets.count, 96)
        XCTAssertEqual(buckets[36], 15)
        XCTAssertEqual(buckets[37], 0)
    }

    func testEmptyDataFallbacks() {
        let aggregator = AnalyticsAggregator()
        let tz = TimeZone(secondsFromGMT: 0)!

        XCTAssertTrue(aggregator.categoryPie(logs: [], tasks: []).isEmpty)
        XCTAssertEqual(aggregator.dayBuckets15m(logs: [], day: makeDate(hour: 0), timeZone: tz), Array(repeating: 0, count: 96))
        XCTAssertTrue(aggregator.durationHistogram(logs: [], binSizeMinutes: 30).isEmpty)
    }
}
