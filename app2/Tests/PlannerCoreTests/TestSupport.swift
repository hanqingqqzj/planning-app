import Foundation

func makeDate(
    year: Int = 2026,
    month: Int = 1,
    day: Int = 1,
    hour: Int,
    minute: Int = 0,
    second: Int = 0,
    timeZone: TimeZone = TimeZone(secondsFromGMT: 0)!
) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = timeZone
    let components = DateComponents(
        year: year,
        month: month,
        day: day,
        hour: hour,
        minute: minute,
        second: second
    )
    return calendar.date(from: components)!
}

func testIntervalsOverlap(
    start lhsStart: Date,
    end lhsEnd: Date,
    start rhsStart: Date,
    end rhsEnd: Date
) -> Bool {
    lhsStart < rhsEnd && rhsStart < lhsEnd
}
