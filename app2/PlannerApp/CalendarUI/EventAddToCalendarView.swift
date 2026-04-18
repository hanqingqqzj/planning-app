#if canImport(SwiftUI) && canImport(EventKit) && canImport(EventKitUI)
import EventKit
import EventKitUI
import PlannerCore
import SwiftUI

final class CalendarEventFactory {
    func makeEvent(instance: TaskInstance, taskTitle: String, store: EKEventStore) -> EKEvent {
        let event = EKEvent(eventStore: store)
        event.title = taskTitle
        event.startDate = instance.plannedStart
        event.endDate = instance.plannedEnd
        event.notes = "Exported from PlannerApp"
        return event
    }
}

struct AddToCalendarSheet: View {
    let instance: TaskInstance
    let taskTitle: String
    @ObservedObject var viewModel: TodayViewModel

    @Environment(\.dismiss) private var dismiss
    private let eventStore = EKEventStore()
    private let factory = CalendarEventFactory()

    var body: some View {
        EKEventEditControllerWrapper(
            eventStore: eventStore,
            event: factory.makeEvent(instance: instance, taskTitle: taskTitle, store: eventStore),
            onSave: {
                viewModel.markExported(instanceId: instance.instanceId)
                dismiss()
            },
            onCancel: {
                dismiss()
            }
        )
    }
}
#endif
