#if canImport(SwiftUI)
import PlannerCore
import SwiftUI
struct TaskDetailEditorSheet: View {
    let instance: TaskInstance
    let task: Task?
    let initialNote: String
    let initialRepeatRule: TaskRepeatRule
    let smartLists: [SmartTaskList]
    let onSave: (String, String, Date, Int, Bool, Int, UUID?, TaskRepeatRule) -> Void

    var body: some View {
        TaskEditorSheet(
            mode: .edit,
            initialTitle: task?.title ?? "Untitled Task",
            initialNote: initialNote,
            initialStart: instance.plannedStart,
            initialDurationMinutes: max(1, instance.plannedDurationMinutes()),
            initialIsMovable: task?.isMovable ?? true,
            initialPrePromptMinutes: max(0, instance.prePromptMinutes),
            initialListID: task?.categoryId,
            initialRepeatRule: initialRepeatRule,
            smartLists: smartLists,
            onSave: onSave
        )
    }
}

struct TaskEditorSheet: View {
    enum Mode {
        case add
        case edit
    }

    @Environment(\.dismiss) private var dismiss

    @State private var title: String
    @State private var note: String
    @State private var startDate: Date
    @State private var durationMinutes: Int
    @State private var isMovable: Bool
    @State private var prePromptMinutes: Int
    @State private var selectedListID: UUID?
    @State private var repeatRule: TaskRepeatRule
    @State private var showRepeatSheet = false

    let mode: Mode
    let smartLists: [SmartTaskList]
    let onSave: (String, String, Date, Int, Bool, Int, UUID?, TaskRepeatRule) -> Void

    init(
        mode: Mode,
        initialTitle: String,
        initialNote: String,
        initialStart: Date,
        initialDurationMinutes: Int,
        initialIsMovable: Bool,
        initialPrePromptMinutes: Int,
        initialListID: UUID?,
        initialRepeatRule: TaskRepeatRule,
        smartLists: [SmartTaskList],
        onSave: @escaping (String, String, Date, Int, Bool, Int, UUID?, TaskRepeatRule) -> Void
    ) {
        self.mode = mode
        self.smartLists = smartLists
        self.onSave = onSave
        _title = State(initialValue: initialTitle)
        _note = State(initialValue: initialNote)
        _startDate = State(initialValue: initialStart)
        _durationMinutes = State(initialValue: max(5, initialDurationMinutes))
        _isMovable = State(initialValue: initialIsMovable)
        _prePromptMinutes = State(initialValue: max(0, initialPrePromptMinutes))
        _selectedListID = State(initialValue: initialListID)
        _repeatRule = State(initialValue: initialRepeatRule)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("任务") {
                    TextField("标题", text: $title)
                    TextField("备注", text: $note)
                }

                Section {
                    DatePicker("开始时间", selection: $startDate)

                    Stepper(value: $durationMinutes, in: 5...720, step: 5) {
                        HStack {
                            Text("时长")
                            Spacer()
                            Text("\(durationMinutes) 分钟")
                                .foregroundStyle(.secondary)
                        }
                    }

                    Stepper(value: $prePromptMinutes, in: 0...180, step: 5) {
                        HStack {
                            Text("提前提醒")
                            Spacer()
                            Text("\(prePromptMinutes) 分钟")
                                .foregroundStyle(.secondary)
                        }
                    }

                    Toggle("可移动", isOn: $isMovable)
                }

                Section {
                    Button {
                        showRepeatSheet = true
                    } label: {
                        HStack {
                            Text("重复")
                            Spacer()
                            Text(repeatRule.displayTitle)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Picker("任务集", selection: $selectedListID) {
                        Text("个人").tag(UUID?.none)
                        ForEach(smartLists) { list in
                            Text(list.name).tag(Optional(list.id))
                        }
                    }
                }
            }
            .navigationTitle(mode == .add ? "新建任务" : "编辑任务")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let safeTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !safeTitle.isEmpty else { return }
                        onSave(
                            safeTitle,
                            note.trimmingCharacters(in: .whitespacesAndNewlines),
                            startDate,
                            durationMinutes,
                            isMovable,
                            prePromptMinutes,
                            selectedListID,
                            repeatRule
                        )
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .sheet(isPresented: $showRepeatSheet) {
                RepeatRulePickerSheet(selection: $repeatRule)
            }
        }
    }
}

struct RepeatRulePickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var selection: TaskRepeatRule
    @State private var customRule: TaskRepeatCustomRule

    init(selection: Binding<TaskRepeatRule>) {
        _selection = selection
        switch selection.wrappedValue {
        case .custom(let rule):
            _customRule = State(initialValue: rule)
        default:
            _customRule = State(initialValue: TaskRepeatCustomRule())
        }
    }

    var body: some View {
        NavigationStack {
            List {
                repeatRow(title: "Never", rule: .never)
                repeatRow(title: "Every Day", rule: .everyDay)
                repeatRow(title: "Every Week", rule: .everyWeek)
                repeatRow(title: "Every 2 Weeks", rule: .every2Weeks)
                repeatRow(title: "Every Month", rule: .everyMonth)
                repeatRow(title: "Every Year", rule: .everyYear)

                NavigationLink {
                    RepeatCustomRuleEditor(rule: $customRule)
                } label: {
                    HStack {
                        Text("Custom")
                        Spacer()
                        if selection.isCustom {
                            Image(systemName: "checkmark")
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                }
            }
            .navigationTitle("重复")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .onChange(of: customRule) { _, newValue in
                selection = .custom(newValue)
            }
        }
    }

    private func repeatRow(title: String, rule: TaskRepeatRule) -> some View {
        Button {
            selection = rule
            dismiss()
        } label: {
            HStack {
                Text(title)
                Spacer()
                if selection == rule {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Color.accentColor)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

struct RepeatCustomRuleEditor: View {
    @Binding var rule: TaskRepeatCustomRule
    private let weekdayOptions: [Weekday] = [.monday, .tuesday, .wednesday, .thursday, .friday, .saturday, .sunday]

    var body: some View {
        Form {
            Section {
                Picker("Frequency", selection: $rule.frequency) {
                    ForEach(TaskRepeatFrequency.allCases, id: \.self) { value in
                        Text(value.displayTitle).tag(value)
                    }
                }

                Stepper(value: $rule.interval, in: 1...12) {
                    HStack {
                        Text("Every")
                        Spacer()
                        Text("\(rule.interval) \(rule.frequency.unitTitle)")
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section("Weekdays") {
                ForEach(weekdayOptions, id: \.rawValue) { (day: Weekday) in
                    Button {
                        toggle(day: day)
                    } label: {
                        HStack {
                            Text(day.displayTitle)
                            Spacer()
                            if rule.weekdays.contains(day) {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .navigationTitle("Custom")
    }

    private func toggle(day: Weekday) {
        if rule.weekdays.contains(day), rule.weekdays.count > 1 {
            rule.weekdays.remove(day)
        } else {
            rule.weekdays.insert(day)
        }
    }
}

#endif
