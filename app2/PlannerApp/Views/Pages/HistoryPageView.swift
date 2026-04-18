#if canImport(SwiftUI)
import PlannerCore
import SwiftUI
struct HistoryPageView: View {
    @ObservedObject var viewModel: TodayViewModel
    @State private var collapsedGroupIDs: Set<String> = []

    var body: some View {
        List {
            let groups = viewModel.groupedHistoryTaskGroups
            if groups.isEmpty {
                Section("任务历史") {
                    Text("暂无历史记录")
                        .foregroundStyle(.secondary)
                }
            } else {
                ForEach(groups) { group in
                    Section {
                        DisclosureGroup(isExpanded: expansionBinding(for: group.id)) {
                            ForEach(group.records) { record in
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text(record.title)
                                            .font(.headline)
                                        if record.isPinned {
                                            Image(systemName: "pin.fill")
                                                .foregroundStyle(.orange)
                                        }
                                        Spacer()
                                    }

                                    Text("开始: \(record.startedAt?.formatted(date: .abbreviated, time: .shortened) ?? "—")")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Text("结束: \(record.endedAt?.formatted(date: .abbreviated, time: .shortened) ?? "—")")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)

                                    HStack(spacing: 10) {
                                        Button("快速添加") {
                                            viewModel.addTaskFromHistory(
                                                recordID: record.id,
                                                start: viewModel.defaultStartForNewTask(from: Date())
                                            )
                                        }
                                        .buttonStyle(.borderedProminent)

                                        Button(record.isPinned ? "取消置顶" : "置顶") {
                                            viewModel.togglePin(historyID: record.id)
                                        }
                                        .buttonStyle(.bordered)
                                    }
                                }
                                .padding(.vertical, 4)
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(role: .destructive) {
                                        viewModel.deleteHistory(recordID: record.id)
                                    } label: {
                                        Label("删除", systemImage: "trash")
                                    }
                                }
                            }
                        } label: {
                            HStack {
                                Text(group.title)
                                    .font(.headline)
                                Spacer()
                                Text("\(group.records.count)")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("任务历史")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
#if canImport(EventKit)
                Button("从日历同步") {
                    viewModel.refreshFromCalendar(force: true)
                }
#endif
            }
        }
    }

    private func expansionBinding(for groupID: String) -> Binding<Bool> {
        Binding(
            get: { !collapsedGroupIDs.contains(groupID) },
            set: { isExpanded in
                if isExpanded {
                    collapsedGroupIDs.remove(groupID)
                } else {
                    collapsedGroupIDs.insert(groupID)
                }
            }
        )
    }
}

#endif
