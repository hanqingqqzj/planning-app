import Foundation

public enum PlanAction {
    case start(UUID)
    case snooze(UUID, minutes: Int)
    case skip(UUID)
    case insertEmergency(title: String, minutes: Int, at: Date)
    case noResponse(UUID)
}
