#if canImport(SwiftUI)
import PlannerCore
import SwiftUI
struct TodayPageView: View {
    @ObservedObject var viewModel: TodayViewModel
    @State private var showAddTaskSheet = false
    @State private var initialStart = Date()
    @State private var isEditingSchedule = false
    @State private var snoozeTarget: TaskInstance?
    @State private var editingInstance: TaskInstance?
    @State private var showDailySummarySheet = false

    private let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        return formatter
    }()

    private var todayItems: [TaskInstance] {
        viewModel.todayDisplayInstances(on: Date())
    }

    var body: some View {
        List {
            Section("今天") {
                if todayItems.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("今天还没有任务")
                            .font(.headline)
                        if isEditingSchedule {
                            Button("添加任务") {
                                initialStart = viewModel.defaultStartForNewTask(from: Date())
                                showAddTaskSheet = true
                            }
                            .buttonStyle(.borderedProminent)
                        } else {
                            Text("点击右上角“修改”进入编辑模式后添加任务")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 8)
                } else {
                    ForEach(todayItems) { instance in
                        let isDone = instance.status == .done
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(Color(hex: viewModel.taskListColorHex(for: instance)))
                                    .frame(width: 8, height: 8)
                                Text(viewModel.taskTitle(for: instance))
                                    .font(.headline)
                                    .strikethrough(isDone, color: .secondary)
                                    .foregroundStyle(isDone ? .secondary : .primary)
                                Spacer()
                                if isEditingSchedule, !isDone {
                                    Image(systemName: "ellipsis")
                                        .font(.title3.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                }
                            }

                            HStack {
                                Spacer()
                                Text("\(timeFormatter.string(from: instance.plannedStart)) - \(timeFormatter.string(from: instance.plannedEnd))   \(max(1, instance.plannedDurationMinutes())) 分钟")
                                    .font(.title3.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10)
                                            .fill(Color.blue)
                                    )
                                Spacer()
                            }

                            if isDone {
                                Text("已完成")
                                    .font(.callout.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            } else {
                                HStack(spacing: 8) {
                                    if instance.status == .inProgress {
                                        Button("完成") {
                                            withAnimation(.easeInOut(duration: 0.28)) {
                                                viewModel.complete(instanceId: instance.instanceId)
                                            }
                                        }
                                        .font(.title3.weight(.semibold))
                                        .buttonStyle(.borderedProminent)
                                    } else {
                                        Button("开始") { viewModel.start(instanceId: instance.instanceId) }
                                            .font(.title3.weight(.semibold))
                                            .buttonStyle(.bordered)
                                    }

                                    Button("延后") { snoozeTarget = instance }
                                        .font(.title3.weight(.semibold))
                                        .buttonStyle(.bordered)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                        .opacity(isDone ? 0.58 : 1.0)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            guard isEditingSchedule, !isDone else { return }
                            editingInstance = instance
                        }
                        .moveDisabled(!isEditingSchedule || isDone)
                    }
                    .onMove { source, destination in
                        viewModel.reorderTodayInstances(on: Date(), from: source, to: destination)
                    }
                }
            }

            if !viewModel.explanations.isEmpty {
                Section("消息") {
                    ForEach(Array(viewModel.explanations.prefix(8).enumerated()), id: \.offset) { _, text in
                        Text(text)
                            .font(.caption)
                    }
                }
            }
        }
        .environment(\.editMode, .constant(isEditingSchedule ? .active : .inactive))
        .navigationTitle("当天")
        .toolbar {
            ToolbarItemGroup(placement: .topBarLeading) {
#if canImport(EventKit)
                Button("从日历同步") {
                    viewModel.refreshFromCalendar(force: true)
                }
#endif
                Button("每日总结") {
                    showDailySummarySheet = true
                }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                if isEditingSchedule {
                    Button("完成") {
                        isEditingSchedule = false
                    }

                    Button {
                        initialStart = viewModel.defaultStartForNewTask(from: Date())
                        showAddTaskSheet = true
                    } label: {
                        Image(systemName: "plus")
                    }
                } else {
                    Button("修改") {
                        isEditingSchedule = true
                    }
                }
            }
        }
        .sheet(isPresented: $showAddTaskSheet) {
            AddTaskSheet(
                initialStart: initialStart,
                smartLists: viewModel.userSmartLists,
                initialListID: nil
            ) { title, note, start, duration, isMovable, prePrompt, listID, repeatRule in
                viewModel.addTask(
                    title: title,
                    start: start,
                    durationMinutes: duration,
                    isMovable: isMovable,
                    prePromptMinutes: prePrompt,
                    listID: listID,
                    note: note,
                    repeatRule: repeatRule
                )
            }
        }
        .sheet(isPresented: $showDailySummarySheet) {
            DailySummarySheet(
                report: viewModel.dailySummaryReport(for: Date())
            )
        }
        .sheet(item: $snoozeTarget) { instance in
            SnoozePickerSheet(initialMinutes: 10) { minutes in
                viewModel.snooze(instanceId: instance.instanceId, minutes: minutes)
            }
        }
        .sheet(item: $editingInstance) { instance in
            TaskDetailEditorSheet(
                instance: instance,
                task: viewModel.task(for: instance),
                initialNote: viewModel.taskNote(for: instance),
                initialRepeatRule: viewModel.repeatRule(for: instance),
                smartLists: viewModel.userSmartLists
            ) { title, note, newStart, durationMinutes, isMovable, prePromptMinutes, listID, repeatRule in
                viewModel.updateTaskDetails(
                    instanceId: instance.instanceId,
                    title: title,
                    note: note,
                    start: newStart,
                    durationMinutes: durationMinutes,
                    isMovable: isMovable,
                    listID: listID,
                    prePromptMinutes: prePromptMinutes,
                    repeatRule: repeatRule
                )
            }
        }
        .alert(
            "任务完成",
            isPresented: Binding(
                get: { viewModel.completionFollowUpPrompt != nil },
                set: { isPresented in
                    if !isPresented {
                        viewModel.handleCompletionFollowUp(.close)
                    }
                }
            )
        ) {
            Button("继续") {
                viewModel.handleCompletionFollowUp(.continue)
            }
            .disabled(viewModel.completionFollowUpPrompt?.nextInstanceId == nil)

            Button("休息5分钟") {
                viewModel.handleCompletionFollowUp(.restFiveMinutes)
            }
            .disabled(viewModel.completionFollowUpPrompt?.nextInstanceId == nil)

            Button("X", role: .cancel) {
                viewModel.handleCompletionFollowUp(.close)
            }
        } message: {
            if let prompt = viewModel.completionFollowUpPrompt {
                if prompt.nextInstanceId == nil {
                    Text("“\(prompt.completedTaskTitle)”已完成。当前没有下一个任务。")
                } else {
                    Text("“\(prompt.completedTaskTitle)”已完成。是否继续？")
                }
            }
        }
    }
}

#endif
