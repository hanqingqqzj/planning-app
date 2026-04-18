import Foundation

public struct CategoryPieSlice: Codable, Equatable {
    public var category: String
    public var minutes: Int
    public var percentage: Double

    public init(category: String, minutes: Int, percentage: Double) {
        self.category = category
        self.minutes = minutes
        self.percentage = percentage
    }
}

public struct HistogramBin: Codable, Equatable {
    public var startMinute: Int
    public var endMinute: Int
    public var count: Int

    public init(startMinute: Int, endMinute: Int, count: Int) {
        self.startMinute = startMinute
        self.endMinute = endMinute
        self.count = count
    }
}
