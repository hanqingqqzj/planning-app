#if canImport(SwiftUI)
import PlannerCore
import SwiftUI

private enum PlannerScreen: Hashable {
    case today
    case overview
    case history
    case taskSet(UUID)
}

struct TodayView: View {
    @StateObject private var viewModel = TodayViewModel()
    @State private var selectedScreen: PlannerScreen? = .today
    @State private var showCreateListSheet = false
    @Environment(\.scenePhase) private var scenePhase
    private let calendarSyncTimer = Timer.publish(every: 600, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationSplitView {
            List(selection: $selectedScreen) {
                Section("Smart Lists") {
                    NavigationLink(value: PlannerScreen.today) {
                        HStack {
                            Label("当天", systemImage: "sun.max.fill")
                            Spacer()
                            Text("\(viewModel.instances(on: Date()).count)")
                                .foregroundStyle(.secondary)
                        }
                    }

                    NavigationLink(value: PlannerScreen.overview) {
                        HStack {
                            Label("总览", systemImage: "calendar")
                            Spacer()
                            Text("\(viewModel.sortedInstances.count)")
                                .foregroundStyle(.secondary)
                        }
                    }

                    NavigationLink(value: PlannerScreen.history) {
                        HStack {
                            Label("任务历史", systemImage: "clock.arrow.circlepath")
                            Spacer()
                            Text("\(viewModel.orderedHistoryRecords.count)")
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section("任务集") {
                    ForEach(viewModel.userSmartLists) { list in
                        NavigationLink(value: PlannerScreen.taskSet(list.id)) {
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(Color(hex: list.colorHex))
                                    .frame(width: 10, height: 10)
                                Text(list.name)
                                Spacer()
                                Text("\(viewModel.smartListTaskCount(listID: list.id))")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }

                Section("状态") {
#if canImport(UserNotifications)
                    HStack {
                        Label("通知", systemImage: viewModel.notificationsAuthorized ? "bell.badge.fill" : "bell.slash")
                        Spacer()
                        Text(viewModel.notificationsAuthorized ? "已开启" : "未开启")
                            .foregroundStyle(.secondary)
                    }
                    if !viewModel.notificationsAuthorized {
                        Button("开启通知与提醒震动") {
                            viewModel.enableNotifications()
                        }
                        .buttonStyle(.borderedProminent)
                    }
#endif
#if canImport(EventKit)
                    Button("同步日历变更") {
                        viewModel.refreshFromCalendar(force: true)
                    }
#endif
                }
            }
            .navigationTitle("Planner")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showCreateListSheet = true
                    } label: {
                        Image(systemName: "folder.badge.plus")
                    }
                }
            }
            .sheet(isPresented: $showCreateListSheet) {
                SmartListEditorSheet(
                    title: "新建任务集",
                    initialName: "",
                    initialNote: "",
                    initialColorHex: "#4F46E5"
                ) { name, note, colorHex in
                    viewModel.createSmartList(name: name, note: note, colorHex: colorHex)
                }
            }
            .task {
#if canImport(UserNotifications)
                viewModel.requestNotificationPermissionIfNeeded()
#endif
#if canImport(EventKit)
                viewModel.refreshFromCalendar(force: true)
#endif
            }
            .onChange(of: scenePhase) { _, newPhase in
#if canImport(EventKit)
                if newPhase == .active {
                    viewModel.refreshFromCalendar()
                }
#endif
            }
            .onReceive(calendarSyncTimer) { _ in
#if canImport(EventKit)
                guard scenePhase == .active else { return }
                viewModel.refreshFromCalendar()
#endif
            }
        } detail: {
            switch selectedScreen ?? .today {
            case .today:
                TodayPageView(viewModel: viewModel)
            case .overview:
                OverviewPageView(viewModel: viewModel)
            case .history:
                HistoryPageView(viewModel: viewModel)
            case .taskSet(let listID):
                TaskSetPageView(viewModel: viewModel, listID: listID)
            }
        }
    }
}

#endif
