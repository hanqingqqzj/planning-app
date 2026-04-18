#if canImport(SwiftUI)
import PlannerCore
import SwiftUI
struct AddTaskSheet: View {
    let initialStart: Date
    let smartLists: [SmartTaskList]
    let initialListID: UUID?
    let onSave: (String, String, Date, Int, Bool, Int, UUID?, TaskRepeatRule) -> Void

    var body: some View {
        TaskEditorSheet(
            mode: .add,
            initialTitle: "",
            initialNote: "",
            initialStart: initialStart,
            initialDurationMinutes: 60,
            initialIsMovable: true,
            initialPrePromptMinutes: 10,
            initialListID: initialListID,
            initialRepeatRule: .never,
            smartLists: smartLists,
            onSave: onSave
        )
    }
}

#endif
