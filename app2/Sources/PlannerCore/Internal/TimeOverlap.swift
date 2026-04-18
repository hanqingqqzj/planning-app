import Foundation

func plannerIntervalsOverlap(
    start lhsStart: Date,
    end lhsEnd: Date,
    start rhsStart: Date,
    end rhsEnd: Date
) -> Bool {
    lhsStart < rhsEnd && rhsStart < lhsEnd
}
