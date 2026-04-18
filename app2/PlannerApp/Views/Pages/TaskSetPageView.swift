#if canImport(SwiftUI)
import PlannerCore
import SwiftUI
struct TaskSetPageView: View {
    @ObservedObject var viewModel: TodayViewModel
    let listID: UUID

    @State private var showEditListSheet = false
    @State private var showAddTaskSheet = false
    @State private var initialStart = Date()

    var body: some View {
        let list = viewModel.smartList(by: listID)
        let entries = viewModel.instances(in: listID)

        List {
            if let list {
                Section("任务集信息") {
                    HStack {
                        Circle()
                            .fill(Color(hex: list.colorHex))
                            .frame(width: 10, height: 10)
                        Text(list.name)
                            .font(.headline)
                    }
                    if !list.note.isEmpty {
                        Text(list.note)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section("任务") {
                if entries.isEmpty {
                    Text("该任务集还没有任务")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(entries) { item in
                        HStack(spacing: 8) {
                            Circle()
                                .fill(Color(hex: viewModel.taskListColorHex(for: item)))
                                .frame(width: 8, height: 8)
                            Text(item.plannedStart.formatted(date: .abbreviated, time: .shortened))
                                .foregroundStyle(.secondary)
                            Text(viewModel.taskTitle(for: item))
                        }
                    }
                }
            }
        }
        .navigationTitle(list?.name ?? "任务集")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
#if canImport(EventKit)
                Button("从日历同步") {
                    viewModel.refreshFromCalendar(force: true)
                }
#endif
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    initialStart = viewModel.defaultStartForNewTask(from: Date())
                    showAddTaskSheet = true
                } label: {
                    Image(systemName: "plus")
                }

                Button {
                    showEditListSheet = true
                } label: {
                    Image(systemName: "pencil")
                }
            }
        }
        .sheet(isPresented: $showAddTaskSheet) {
            AddTaskSheet(
                initialStart: initialStart,
                smartLists: viewModel.userSmartLists,
                initialListID: listID
            ) { title, note, start, duration, isMovable, prePrompt, selectedListID, repeatRule in
                viewModel.addTask(
                    title: title,
                    start: start,
                    durationMinutes: duration,
                    isMovable: isMovable,
                    prePromptMinutes: prePrompt,
                    listID: selectedListID,
                    note: note,
                    repeatRule: repeatRule
                )
            }
        }
        .sheet(isPresented: $showEditListSheet) {
            if let list {
                SmartListEditorSheet(
                    title: "编辑任务集",
                    initialName: list.name,
                    initialNote: list.note,
                    initialColorHex: list.colorHex
                ) { name, note, colorHex in
                    viewModel.updateSmartList(listID: list.id, name: name, note: note, colorHex: colorHex)
                }
            }
        }
    }
}

#endif
