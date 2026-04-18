import Foundation

public final class AnalyticsAggregator {
    private let calendar: Calendar

    public init(calendar: Calendar = .current) {
        self.calendar = calendar
    }

    public func categoryPie(logs: [ExecutionLog], tasks: [Task]) -> [CategoryPieSlice] {
        let tasksByID = Dictionary(uniqueKeysWithValues: tasks.map { ($0.id, $0) })

        var minutesByCategory: [String: Int] = [:]
        for log in logs {
            let minutes = log.actualDurationMinutes()
            guard minutes > 0 else { continue }

            let category: String
            if let taskID = log.taskId, let task = tasksByID[taskID], let categoryID = task.categoryId {
                category = categoryID.uuidString
            } else {
                category = "uncategorized"
            }
            minutesByCategory[category, default: 0] += minutes
        }

        let totalMinutes = minutesByCategory.values.reduce(0, +)
        guard totalMinutes > 0 else { return [] }

        return minutesByCategory
            .map { category, minutes in
                CategoryPieSlice(
                    category: category,
                    minutes: minutes,
                    percentage: (Double(minutes) / Double(totalMinutes)) * 100
                )
            }
            .sorted { $0.category < $1.category }
    }

    public func dayBuckets15m(logs: [ExecutionLog], day: Date, timeZone: TimeZone) -> [Int] {
        var localCalendar = calendar
        localCalendar.timeZone = timeZone

        guard let dayInterval = localCalendar.dateInterval(of: .day, for: day) else {
            return Array(repeating: 0, count: 96)
        }

        var bucketSeconds = Array(repeating: 0, count: 96)

        for log in logs {
            for interval in activeIntervals(for: log) {
                let clippedStart = max(interval.start, dayInterval.start)
                let clippedEnd = min(interval.end, dayInterval.end)
                guard clippedStart < clippedEnd else { continue }

                var cursor = clippedStart
                while cursor < clippedEnd {
                    let offsetSeconds = cursor.timeIntervalSince(dayInterval.start)
                    let bucketIndex = min(95, max(0, Int(offsetSeconds / (15 * 60))))
                    let bucketStart = dayInterval.start.addingTimeInterval(TimeInterval(bucketIndex * 15 * 60))
                    let bucketEnd = bucketStart.addingTimeInterval(15 * 60)
                    let segmentEnd = min(bucketEnd, clippedEnd)

                    bucketSeconds[bucketIndex] += Int(segmentEnd.timeIntervalSince(cursor))
                    cursor = segmentEnd
                }
            }
        }

        return bucketSeconds.map { $0 / 60 }
    }

    public func durationHistogram(logs: [ExecutionLog], binSizeMinutes: Int) -> [HistogramBin] {
        guard binSizeMinutes > 0 else { return [] }

        var counts: [Int: Int] = [:]
        for log in logs {
            let duration = max(0, log.actualDurationMinutes())
            let binStart = (duration / binSizeMinutes) * binSizeMinutes
            counts[binStart, default: 0] += 1
        }

        return counts.keys.sorted().map { start in
            HistogramBin(
                startMinute: start,
                endMinute: start + binSizeMinutes,
                count: counts[start] ?? 0
            )
        }
    }

    private func activeIntervals(for log: ExecutionLog) -> [DateInterval] {
        let logEnd = log.endedAt ?? log.startedAt
        guard log.startedAt < logEnd else { return [] }

        let sortedPauses = log.pauseSegments.sorted { $0.start < $1.start }
        var cursor = log.startedAt
        var intervals: [DateInterval] = []

        for pause in sortedPauses {
            let pauseStart = max(log.startedAt, pause.start)
            let pauseEnd = min(logEnd, max(pause.end, pauseStart))

            if cursor < pauseStart {
                intervals.append(DateInterval(start: cursor, end: pauseStart))
            }

            if cursor < pauseEnd {
                cursor = pauseEnd
            }
        }

        if cursor < logEnd {
            intervals.append(DateInterval(start: cursor, end: logEnd))
        }

        return intervals
    }
}
