#if canImport(Foundation)
import Combine
import Foundation
import PlannerCore
#if canImport(AVFoundation)
import AVFoundation
#endif
#if canImport(EventKit)
import EventKit
#endif
#if canImport(UserNotifications)
import UserNotifications
#endif

struct HistoryTaskGroup: Identifiable, Equatable {
    var id: String
    var title: String
    var listID: UUID?
    var records: [TaskHistoryRecord]
}

enum CompletionFollowUpAction {
    case `continue`
    case restFiveMinutes
    case close
}

struct CompletionFollowUpPrompt: Identifiable, Equatable {
    var id: UUID
    var completedInstanceId: UUID
    var completedTaskTitle: String
    var nextInstanceId: UUID?

    init(
        id: UUID = UUID(),
        completedInstanceId: UUID,
        completedTaskTitle: String,
        nextInstanceId: UUID?
    ) {
        self.id = id
        self.completedInstanceId = completedInstanceId
        self.completedTaskTitle = completedTaskTitle
        self.nextInstanceId = nextInstanceId
    }
}

struct DailySummarySlice: Identifiable, Equatable {
    var id: String { listID?.uuidString ?? "other" }
    var listID: UUID?
    var listName: String
    var actualMinutes: Int
    var percentage: Double
}

struct DailySummaryGroupStat: Identifiable, Equatable {
    var id: String { listID?.uuidString ?? "other" }
    var listID: UUID?
    var listName: String
    var estimatedMinutes: Int
    var actualMinutes: Int

    var errorPercentage: Double {
        guard actualMinutes > 0 else { return 0 }
        return (Double(actualMinutes - estimatedMinutes) / Double(actualMinutes)) * 100
    }
}

struct DailySummaryReport: Equatable {
    var day: Date
    var slices: [DailySummarySlice]
    var groups: [DailySummaryGroupStat]
    var totalEstimatedMinutes: Int
    var totalActualMinutes: Int
    var totalErrorPercentage: Double
    var evaluation: String
}

@MainActor
final class TodayViewModel: ObservableObject {
    @Published private(set) var tasks: [Task] = []
    @Published private(set) var instances: [TaskInstance] = []
    @Published private(set) var conflicts: [ScheduleConflict] = []
    @Published private(set) var explanations: [String] = []
    @Published private(set) var exportedInstanceIDs: Set<UUID> = []
    @Published private(set) var smartLists: [SmartTaskList] = []
    @Published private(set) var taskHistory: [TaskHistoryRecord] = []
    @Published var completionFollowUpPrompt: CompletionFollowUpPrompt?
#if canImport(UserNotifications)
    @Published private(set) var notificationsAuthorized: Bool = false
    @Published private(set) var scheduledNotificationCount: Int = 0
#endif

    private let repository: PlannerRepository
    private let appStateStore: AppStateStore
    private let scheduler: PlannerCore.Scheduler
    private let stateMachine: PlanStateMachine
    private let nowProvider: () -> Date
    private let calendar: Calendar
#if canImport(UserNotifications)
    private let notificationManager: NotificationManaging
#endif
#if canImport(EventKit)
    private let calendarSyncManager: CalendarSyncManaging
#endif

    private var appState = PlannerAppStateSnapshot()
    private var lastPraisePhrase: String?
    private var lastEncouragementPhrase: String?
#if canImport(EventKit)
    private var isRefreshingCalendar = false
    private var lastCalendarPullAt: Date?
#endif
#if canImport(AVFoundation)
    private let speechSynthesizer = AVSpeechSynthesizer()
#endif

#if canImport(UserNotifications) && canImport(EventKit)
    init(
        nowProvider: @escaping () -> Date = Date.init,
        repository: PlannerRepository? = nil,
        notificationManager: NotificationManaging = SystemNotificationManager(),
        calendarSyncManager: CalendarSyncManaging = AutoCalendarSyncManager()
    ) {
        self.nowProvider = nowProvider
        self.calendar = Self.makeCalendar()
        let scheduler = PlannerCore.Scheduler(calendar: calendar)
        self.scheduler = scheduler
        self.stateMachine = PlanStateMachine(scheduler: scheduler)
        self.notificationManager = notificationManager
        self.calendarSyncManager = calendarSyncManager
        self.repository = repository ?? Self.makeDefaultRepository()
        self.appStateStore = Self.makeDefaultAppStateStore()

        loadFromStore()

        _Concurrency.Task { [weak self] in
            guard let self else { return }
            self.notificationsAuthorized = await self.notificationManager.authorizationStatus().allowsScheduling
        }
    }
#elseif canImport(UserNotifications)
    init(
        nowProvider: @escaping () -> Date = Date.init,
        repository: PlannerRepository? = nil,
        notificationManager: NotificationManaging = SystemNotificationManager()
    ) {
        self.nowProvider = nowProvider
        self.calendar = Self.makeCalendar()
        let scheduler = PlannerCore.Scheduler(calendar: calendar)
        self.scheduler = scheduler
        self.stateMachine = PlanStateMachine(scheduler: scheduler)
        self.notificationManager = notificationManager
        self.repository = repository ?? Self.makeDefaultRepository()
        self.appStateStore = Self.makeDefaultAppStateStore()

        loadFromStore()

        _Concurrency.Task { [weak self] in
            guard let self else { return }
            self.notificationsAuthorized = await self.notificationManager.authorizationStatus().allowsScheduling
        }
    }
#elseif canImport(EventKit)
    init(
        nowProvider: @escaping () -> Date = Date.init,
        repository: PlannerRepository? = nil,
        calendarSyncManager: CalendarSyncManaging = AutoCalendarSyncManager()
    ) {
        self.nowProvider = nowProvider
        self.calendar = Self.makeCalendar()
        let scheduler = PlannerCore.Scheduler(calendar: calendar)
        self.scheduler = scheduler
        self.stateMachine = PlanStateMachine(scheduler: scheduler)
        self.calendarSyncManager = calendarSyncManager
        self.repository = repository ?? Self.makeDefaultRepository()
        self.appStateStore = Self.makeDefaultAppStateStore()

        loadFromStore()
    }
#else
    init(
        nowProvider: @escaping () -> Date = Date.init,
        repository: PlannerRepository? = nil
    ) {
        self.nowProvider = nowProvider
        self.calendar = Self.makeCalendar()
        let scheduler = PlannerCore.Scheduler(calendar: calendar)
        self.scheduler = scheduler
        self.stateMachine = PlanStateMachine(scheduler: scheduler)
        self.repository = repository ?? Self.makeDefaultRepository()
        self.appStateStore = Self.makeDefaultAppStateStore()

        loadFromStore()
    }
#endif

    var sortedInstances: [TaskInstance] {
        instances.sorted { $0.plannedStart < $1.plannedStart }
    }

    var userSmartLists: [SmartTaskList] {
        smartLists.sorted { $0.createdAt < $1.createdAt }
    }

    var orderedHistoryRecords: [TaskHistoryRecord] {
        sortHistoryRecords(taskHistory)
    }

    var groupedHistoryTaskGroups: [HistoryTaskGroup] {
        let knownLists = userSmartLists
        let knownListIDs = Set(knownLists.map(\.id))
        var grouped: [UUID?: [TaskHistoryRecord]] = [:]

        for record in taskHistory {
            let groupKey: UUID?
            if let listID = record.listId, knownListIDs.contains(listID) {
                groupKey = listID
            } else {
                groupKey = nil
            }
            grouped[groupKey, default: []].append(record)
        }

        var result: [HistoryTaskGroup] = []
        for list in knownLists {
            let records = grouped[list.id] ?? []
            guard !records.isEmpty else { continue }
            result.append(
                HistoryTaskGroup(
                    id: "list-\(list.id.uuidString)",
                    title: list.name,
                    listID: list.id,
                    records: sortHistoryRecords(records)
                )
            )
        }

        let others = grouped[nil] ?? []
        if !others.isEmpty {
            result.append(
                HistoryTaskGroup(
                    id: "other",
                    title: "其他",
                    listID: nil,
                    records: sortHistoryRecords(others)
                )
            )
        }

        return result
    }

    func instances(on day: Date) -> [TaskInstance] {
        sortedInstances.filter { calendar.isDate($0.plannedStart, inSameDayAs: day) }
    }

    func todayDisplayInstances(on day: Date) -> [TaskInstance] {
        instances(on: day).sorted { lhs, rhs in
            let lhsDone = lhs.status == .done
            let rhsDone = rhs.status == .done
            if lhsDone != rhsDone {
                return !lhsDone
            }
            if lhs.plannedStart == rhs.plannedStart {
                return lhs.plannedEnd < rhs.plannedEnd
            }
            return lhs.plannedStart < rhs.plannedStart
        }
    }

    func instances(in listID: UUID) -> [TaskInstance] {
        let taskIDs = Set(tasks.filter { $0.categoryId == listID }.map(\.id))
        return sortedInstances.filter { taskIDs.contains($0.taskId) && $0.status != .done }
    }

    func smartList(by listID: UUID) -> SmartTaskList? {
        smartLists.first { $0.id == listID }
    }

    func smartListTaskCount(listID: UUID) -> Int {
        instances(in: listID).count
    }

    func taskTitle(for instance: TaskInstance) -> String {
        tasks.first(where: { $0.id == instance.taskId })?.title ?? "Untitled Task"
    }

    func task(for instance: TaskInstance) -> Task? {
        tasks.first(where: { $0.id == instance.taskId })
    }

    func repeatRule(for instance: TaskInstance) -> TaskRepeatRule {
        guard let task = task(for: instance) else { return .never }
        return repeatRule(for: task, referenceDate: instance.plannedStart)
    }

    func taskNote(for instance: TaskInstance) -> String {
        guard
            let historyID = appState.links.first(where: { $0.taskId == instance.taskId })?.historyId,
            let history = appState.history.first(where: { $0.id == historyID })
        else {
            return ""
        }
        return history.note
    }

    func calendarDisplayName(for listID: UUID?) -> String {
        guard let listID else { return "个人" }
        return smartList(by: listID)?.name ?? "个人"
    }

    func taskListColorHex(for instance: TaskInstance) -> String {
        guard
            let task = tasks.first(where: { $0.id == instance.taskId }),
            let listID = task.categoryId,
            let list = smartList(by: listID)
        else {
            return "#9CA3AF"
        }
        return list.colorHex
    }

    func defaultStartForNewTask(from anchor: Date) -> Date {
        let now = stripSeconds(from: nowProvider())
        if instances.isEmpty {
            let minimumStart = calendar.date(byAdding: .minute, value: 10, to: now) ?? now.addingTimeInterval(10 * 60)
            return max(stripSeconds(from: anchor), minimumStart)
        }
        return roundUpToFiveMinutes(stripSeconds(from: anchor))
    }

    func dailySummaryReport(for day: Date) -> DailySummaryReport {
        let completed = instances(on: day).filter { $0.status == .done }
        let tasksByID = Dictionary(uniqueKeysWithValues: tasks.map { ($0.id, $0) })
        let listNames = Dictionary(uniqueKeysWithValues: smartLists.map { ($0.id, $0.name) })

        struct Bucket {
            var estimated: Int = 0
            var actual: Int = 0
        }

        var buckets: [UUID?: Bucket] = [:]
        for instance in completed {
            guard let task = tasksByID[instance.taskId] else { continue }
            let key = task.categoryId
            var bucket = buckets[key, default: Bucket()]
            bucket.estimated += max(1, task.defaultEstimateMinutes)
            bucket.actual += max(1, instance.plannedDurationMinutes())
            buckets[key] = bucket
        }

        let groups = buckets.map { key, bucket in
            DailySummaryGroupStat(
                listID: key,
                listName: key.flatMap { listNames[$0] } ?? "其他",
                estimatedMinutes: bucket.estimated,
                actualMinutes: bucket.actual
            )
        }
        .sorted { lhs, rhs in
            if lhs.actualMinutes == rhs.actualMinutes {
                return lhs.listName < rhs.listName
            }
            return lhs.actualMinutes > rhs.actualMinutes
        }

        let totalActual = groups.reduce(0) { $0 + $1.actualMinutes }
        let slices: [DailySummarySlice]
        if totalActual > 0 {
            slices = groups.map {
                DailySummarySlice(
                    listID: $0.listID,
                    listName: $0.listName,
                    actualMinutes: $0.actualMinutes,
                    percentage: (Double($0.actualMinutes) / Double(totalActual)) * 100
                )
            }
        } else {
            slices = []
        }

        let totalEstimated = groups.reduce(0) { $0 + $1.estimatedMinutes }
        let totalError: Double
        if totalActual > 0 {
            totalError = (Double(totalActual - totalEstimated) / Double(totalActual)) * 100
        } else {
            totalError = 0
        }

        return DailySummaryReport(
            day: day,
            slices: slices,
            groups: groups,
            totalEstimatedMinutes: totalEstimated,
            totalActualMinutes: totalActual,
            totalErrorPercentage: totalError,
            evaluation: summaryEvaluation(for: totalError, hasCompletedTasks: totalActual > 0)
        )
    }

    func addTask(
        title: String,
        start: Date,
        durationMinutes: Int,
        isMovable: Bool,
        prePromptMinutes: Int,
        listID: UUID? = nil,
        note: String = "",
        repeatRule: TaskRepeatRule = .never
    ) {
        let cleanedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedTitle.isEmpty else { return }

        let existingHistory = historyRecord(matchingTitle: cleanedTitle)
        let safeDuration = max(1, existingHistory?.defaultDurationMinutes ?? durationMinutes)
        let safePrePrompt = max(0, prePromptMinutes)
        let safeNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let safeRepeatRule = repeatRule
        let requestedStart = stripSeconds(from: start)
        let minimumFirstStart = calendar.date(byAdding: .minute, value: 10, to: stripSeconds(from: nowProvider()))
            ?? nowProvider().addingTimeInterval(10 * 60)
        let normalizedStart: Date
        if instances.isEmpty {
            normalizedStart = max(requestedStart, minimumFirstStart)
        } else {
            normalizedStart = requestedStart
        }

        let task = Task(
            title: cleanedTitle,
            categoryId: listID,
            defaultEstimateMinutes: safeDuration,
            isMovable: isMovable,
            isSplittable: false,
            prePromptMinutes: safePrePrompt,
            hardOverdueMinutes: 120,
            recurrence: recurrence(from: safeRepeatRule, referenceDate: normalizedStart)
        )
        let instance = TaskInstance(
            taskId: task.id,
            plannedStart: normalizedStart,
            plannedEnd: normalizedStart.addingTimeInterval(TimeInterval(safeDuration * 60)),
            status: .planned,
            prePromptMinutes: safePrePrompt,
            hardOverdueMinutes: 120
        )
        let historyRecordID: UUID

        do {
            if let existingHistory, let index = appState.history.firstIndex(where: { $0.id == existingHistory.id }) {
                appState.history[index].defaultDurationMinutes = safeDuration
                appState.history[index].prePromptMinutes = safePrePrompt
                appState.history[index].isMovable = isMovable
                appState.history[index].note = safeNote
                appState.history[index].listId = listID
                appState.history[index].lastUsedAt = nowProvider()
                historyRecordID = existingHistory.id
            } else {
                let newHistoryRecord = TaskHistoryRecord(
                    title: cleanedTitle,
                    defaultDurationMinutes: safeDuration,
                    prePromptMinutes: safePrePrompt,
                    isMovable: isMovable,
                    note: safeNote,
                    listId: listID,
                    createdAt: nowProvider(),
                    lastUsedAt: nowProvider()
                )
                appState.history.append(newHistoryRecord)
                historyRecordID = newHistoryRecord.id
            }

            try repository.upsertTask(task)
            try repository.upsertInstance(instance)
            upsertRepeatSetting(taskID: task.id, rule: safeRepeatRule)

            upsertLink(taskID: task.id, historyID: historyRecordID)
            saveAppState()
            try normalizeScheduleForDay(containing: normalizedStart)

            loadFromStore()
            prependExplanation("Added task \"\(cleanedTitle)\".")
            syncNotificationsAfterDataChange()
            syncCalendarForInstances(instances(on: normalizedStart))
        } catch {
            prependExplanation("Failed to add task: \(error.localizedDescription)")
        }
    }

    func addTaskFromHistory(recordID: UUID, start: Date) {
        guard let record = appState.history.first(where: { $0.id == recordID }) else { return }
        updateHistory(recordID: recordID, startedAt: nil, endedAt: nil, touchUsedAt: true, incrementUsageCount: true)
        addTask(
            title: record.title,
            start: start,
            durationMinutes: record.defaultDurationMinutes,
            isMovable: record.isMovable,
            prePromptMinutes: record.prePromptMinutes,
            listID: record.listId,
            note: record.note
        )
    }

    func createSmartList(name: String, note: String, colorHex: String) {
        let cleanedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedName.isEmpty else { return }
        guard !smartLists.contains(where: { $0.colorHex.caseInsensitiveCompare(colorHex) == .orderedSame }) else {
            prependExplanation("Color is already used by another task set.")
            return
        }
        let list = SmartTaskList(name: cleanedName, note: note, colorHex: colorHex)
        appState.smartLists.append(list)
        saveAppState()
        publishAppState()
        prependExplanation("Created task set \"\(cleanedName)\".")
    }

    func updateSmartList(listID: UUID, name: String, note: String, colorHex: String) {
        guard let index = appState.smartLists.firstIndex(where: { $0.id == listID }) else { return }
        let cleanedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedName.isEmpty else { return }
        guard !smartLists.contains(where: { $0.id != listID && $0.colorHex.caseInsensitiveCompare(colorHex) == .orderedSame }) else {
            prependExplanation("Color is already used by another task set.")
            return
        }

        appState.smartLists[index].name = cleanedName
        appState.smartLists[index].note = note
        appState.smartLists[index].colorHex = colorHex
        saveAppState()
        publishAppState()
        prependExplanation("Updated task set \"\(cleanedName)\".")
    }

    func togglePin(historyID: UUID) {
        guard let index = appState.history.firstIndex(where: { $0.id == historyID }) else { return }
        appState.history[index].isPinned.toggle()
        saveAppState()
        publishAppState()
    }

    func start(instanceId: UUID) {
        guard let current = instances.first(where: { $0.instanceId == instanceId }) else { return }
        let now = nowProvider()

        var updated = current
        let durationMinutes = max(1, current.plannedDurationMinutes())
        updated.status = .inProgress
        updated.plannedStart = now
        updated.plannedEnd = now.addingTimeInterval(TimeInterval(durationMinutes * 60))

        do {
            try repository.upsertInstance(updated)
            try shiftFollowingInstances(afterPrioritized: updated)
            loadFromStore()
            updateHistoryForTask(taskID: updated.taskId, startedAt: now, endedAt: nil)
            prependExplanation("Started \"\(taskTitle(for: updated))\".")
            syncNotificationsAfterDataChange()
            syncCalendarForInstances(instances(on: now))
        } catch {
            prependExplanation("Failed to start task: \(error.localizedDescription)")
        }
    }

    func snooze(instanceId: UUID, minutes: Int = 10) {
        apply(action: .snooze(instanceId, minutes: minutes))
    }

    func reorderTodayInstances(on day: Date, from source: IndexSet, to destination: Int) {
        var ordered = todayDisplayInstances(on: day)
        ordered.move(fromOffsets: source, toOffset: destination)

        let activeOrdered = ordered.filter { $0.status != .done }
        guard let anchorStart = activeOrdered.map(\.plannedStart).min() else { return }

        do {
            var cursor = anchorStart
            for instance in activeOrdered {
                var updated = instance
                let durationMinutes = max(1, instance.plannedDurationMinutes())
                updated.plannedStart = cursor
                updated.plannedEnd = cursor.addingTimeInterval(TimeInterval(durationMinutes * 60))
                cursor = updated.plannedEnd
                try repository.upsertInstance(updated)
            }

            loadFromStore()
            prependExplanation("Reordered today's tasks.")
            syncNotificationsAfterDataChange()
            syncCalendarForInstances(instances(on: day))
        } catch {
            prependExplanation("Failed to reorder tasks: \(error.localizedDescription)")
        }
    }

    func updateInstanceStart(instanceId: UUID, newStart: Date) {
        updateInstanceSchedule(instanceId: instanceId, newStart: newStart, durationMinutes: nil)
    }

    func updateInstanceSchedule(instanceId: UUID, newStart: Date, durationMinutes: Int?) {
        guard let current = instances.first(where: { $0.instanceId == instanceId }) else { return }
        guard current.status != .done else { return }

        let originalStart = current.plannedStart
        var updated = current
        let updatedDuration = max(1, durationMinutes ?? current.plannedDurationMinutes())
        updated.plannedStart = newStart
        updated.plannedEnd = newStart.addingTimeInterval(TimeInterval(updatedDuration * 60))

        do {
            if let task = tasks.first(where: { $0.id == current.taskId }) {
                var updatedTask = task
                updatedTask.defaultEstimateMinutes = updatedDuration
                try repository.upsertTask(updatedTask)
            }
            try repository.upsertInstance(updated)
            try shiftFollowingInstances(afterPrioritized: updated)
            updateHistoryDurationForTask(taskID: current.taskId, durationMinutes: updatedDuration)
            loadFromStore()
            prependExplanation("Updated start time for \"\(taskTitle(for: updated))\".")
            syncNotificationsAfterDataChange()

            var syncSet: [TaskInstance] = []
            syncSet.append(contentsOf: instances(on: originalStart))
            syncSet.append(contentsOf: instances(on: newStart))
            let deduped = Dictionary(grouping: syncSet, by: \.instanceId).compactMap { $0.value.first }
            syncCalendarForInstances(deduped)
        } catch {
            prependExplanation("Failed to update start time: \(error.localizedDescription)")
        }
    }

    func updateTaskDetails(
        instanceId: UUID,
        title: String,
        note: String,
        start: Date,
        durationMinutes: Int,
        isMovable: Bool,
        listID: UUID?,
        prePromptMinutes: Int,
        repeatRule: TaskRepeatRule
    ) {
        guard let current = instances.first(where: { $0.instanceId == instanceId }) else { return }
        guard let currentTask = tasks.first(where: { $0.id == current.taskId }) else { return }
        guard current.status != .done else { return }

        let cleanedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedTitle.isEmpty else { return }

        let normalizedStart = stripSeconds(from: start)
        let safeDuration = max(1, durationMinutes)
        let normalizedEnd = normalizedStart.addingTimeInterval(TimeInterval(safeDuration * 60))
        let safePrePrompt = max(0, prePromptMinutes)
        let safeNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let originalStart = current.plannedStart

        var updatedTask = currentTask
        updatedTask.title = cleanedTitle
        updatedTask.categoryId = listID
        updatedTask.defaultEstimateMinutes = safeDuration
        updatedTask.isMovable = isMovable
        updatedTask.prePromptMinutes = safePrePrompt
        updatedTask.recurrence = recurrence(from: repeatRule, referenceDate: normalizedStart)

        var updatedInstance = current
        updatedInstance.plannedStart = normalizedStart
        updatedInstance.plannedEnd = normalizedEnd
        updatedInstance.prePromptMinutes = safePrePrompt

        do {
            try repository.upsertTask(updatedTask)
            try repository.upsertInstance(updatedInstance)
            try shiftFollowingInstances(afterPrioritized: updatedInstance)
            upsertHistoryMetadataForTask(
                taskID: updatedTask.id,
                title: cleanedTitle,
                note: safeNote,
                listID: listID,
                durationMinutes: safeDuration,
                prePromptMinutes: safePrePrompt,
                isMovable: updatedTask.isMovable
            )
            upsertRepeatSetting(taskID: updatedTask.id, rule: repeatRule)
            loadFromStore()
            prependExplanation("Updated details for \"\(cleanedTitle)\".")
            syncNotificationsAfterDataChange()

            var syncSet: [TaskInstance] = []
            syncSet.append(contentsOf: instances(on: originalStart))
            syncSet.append(contentsOf: instances(on: normalizedStart))
            let deduped = Dictionary(grouping: syncSet, by: \.instanceId).compactMap { $0.value.first }
            syncCalendarForInstances(deduped)
        } catch {
            prependExplanation("Failed to update task details: \(error.localizedDescription)")
        }
    }

    func deleteHistory(recordID: UUID) {
        appState.history.removeAll { $0.id == recordID }
        appState.links.removeAll { $0.historyId == recordID }
        saveAppState()
        publishAppState()
    }

    func skip(instanceId: UUID) {
        apply(action: .skip(instanceId))
    }

    func noResponse(instanceId: UUID) {
        apply(action: .noResponse(instanceId))
    }

    func insertEmergency(minutes: Int = 30) {
        apply(action: .insertEmergency(title: "Emergency", minutes: minutes, at: nowProvider()))
    }

    func complete(instanceId: UUID) {
        guard let current = instances.first(where: { $0.instanceId == instanceId }) else { return }
        let now = nowProvider()
        let plannedEndBeforeCompletion = current.plannedEnd
        var updated = current
        updated.status = .done
        if updated.plannedStart > now {
            updated.plannedStart = now
        }
        updated.plannedEnd = now

        do {
            try repository.upsertInstance(updated)
            loadFromStore()
            updateHistoryForTask(taskID: updated.taskId, startedAt: nil, endedAt: now)
            let completionMessage = completionFeedbackMessage(plannedEnd: plannedEndBeforeCompletion, actualEnd: now)
            prependExplanation("Completed \"\(taskTitle(for: updated))\".")
            prependExplanation(completionMessage)
            speakCompletionFeedback(completionMessage)

            let nextID = nextPendingInstance(after: now, excluding: updated.instanceId)?.instanceId
            completionFollowUpPrompt = CompletionFollowUpPrompt(
                completedInstanceId: updated.instanceId,
                completedTaskTitle: taskTitle(for: updated),
                nextInstanceId: nextID
            )
            syncNotificationsAfterDataChange()
            syncCalendarForInstances([updated])
        } catch {
            prependExplanation("Failed to complete task: \(error.localizedDescription)")
        }
    }

    func handleCompletionFollowUp(_ action: CompletionFollowUpAction) {
        guard let prompt = completionFollowUpPrompt else { return }
        completionFollowUpPrompt = nil

        guard let nextInstanceID = prompt.nextInstanceId else { return }
        switch action {
        case .continue:
            start(instanceId: nextInstanceID)
        case .restFiveMinutes:
            restFiveMinutesBeforeNextTask(instanceID: nextInstanceID)
        case .close:
            break
        }
    }

    func markExported(instanceId: UUID) {
        exportedInstanceIDs.insert(instanceId)
    }

    func isExported(instanceId: UUID) -> Bool {
        exportedInstanceIDs.contains(instanceId)
    }

#if canImport(EventKit)
    func refreshFromCalendar(force: Bool = false) {
        guard !isRefreshingCalendar else { return }
        isRefreshingCalendar = true

        _Concurrency.Task { @MainActor [weak self] in
            guard let self else { return }
            defer { self.isRefreshingCalendar = false }

            let granted = await self.calendarSyncManager.requestAccessIfNeeded()
            guard granted else { return }

            do {
                let now = self.nowProvider()
                let snapshots = try await self.calendarSyncManager.fetchEvents(in: self.calendarPullWindow(anchor: now))
                let filteredSnapshots = self.filterSnapshotsForReverseSync(snapshots, force: force)
                guard !filteredSnapshots.isEmpty else {
                    self.lastCalendarPullAt = now
                    return
                }

                let changeCount = try self.applyReverseCalendarSnapshots(filteredSnapshots)
                self.lastCalendarPullAt = now

                guard changeCount > 0 else { return }
                self.loadFromStore()
                self.syncNotificationsAfterDataChange()
                self.prependExplanation("Synced \(changeCount) calendar change(s) to app.")
            } catch {
                self.prependExplanation("Calendar reverse sync failed: \(error.localizedDescription)")
            }
        }
    }
#endif

#if canImport(UserNotifications)
    func requestNotificationPermissionIfNeeded() {
        _Concurrency.Task { [weak self] in
            guard let self else { return }
            let status = await self.notificationManager.authorizationStatus()
            self.notificationsAuthorized = status.allowsScheduling
            guard status == .notDetermined else { return }
            let granted = await self.notificationManager.requestAuthorization()
            self.notificationsAuthorized = granted
            if granted {
                await self.scheduleNotifications()
                self.prependExplanation("Notifications enabled with sound.")
            } else {
                self.prependExplanation("Notification permission denied.")
            }
        }
    }

    func enableNotifications() {
        _Concurrency.Task { [weak self] in
            guard let self else { return }
            let granted = await self.notificationManager.requestAuthorization()
            self.notificationsAuthorized = granted
            if granted {
                await self.scheduleNotifications()
                self.prependExplanation("Notifications enabled.")
            } else {
                self.prependExplanation("Notification permission denied.")
            }
        }
    }

    func scheduleNotificationsManually() {
        _Concurrency.Task { [weak self] in
            guard let self else { return }
            guard self.notificationsAuthorized else { return }
            await self.scheduleNotifications()
            self.prependExplanation("Scheduled \(self.scheduledNotificationCount) notifications in 72h horizon.")
        }
    }
#endif

    private func apply(action: PlanAction) {
        let result = stateMachine.apply(
            action: action,
            instances: instances,
            tasks: tasks,
            busy: [],
            now: nowProvider()
        )

        do {
            try persistTasksForInstancesIfNeeded(result.instances)
            try persistInstances(result.instances)
            let affectedDays = Set(result.instances.map { calendar.startOfDay(for: $0.plannedStart) })
            for day in affectedDays {
                try normalizeScheduleForDay(containing: day)
            }
            loadFromStore()
            conflicts = result.conflicts
            explanations = result.explanations.isEmpty ? explanations : result.explanations
            syncNotificationsAfterDataChange()
            syncCalendarForInstances(result.instances)
        } catch {
            prependExplanation("Failed to apply action: \(error.localizedDescription)")
        }
    }

    private func persistTasksForInstancesIfNeeded(_ updatedInstances: [TaskInstance]) throws {
        let knownTaskIDs = Set(tasks.map(\.id))
        let missingTaskIDs = Set(updatedInstances.map(\.taskId)).subtracting(knownTaskIDs)
        guard !missingTaskIDs.isEmpty else { return }

        for taskID in missingTaskIDs {
            let emergencyTask = Task(
                id: taskID,
                title: "Emergency Task",
                defaultEstimateMinutes: 30,
                isMovable: false,
                isSplittable: false,
                prePromptMinutes: 0,
                hardOverdueMinutes: 0,
                recurrence: .none
            )
            try repository.upsertTask(emergencyTask)
        }
    }

    private func persistInstances(_ updatedInstances: [TaskInstance]) throws {
        for instance in updatedInstances {
            try repository.upsertInstance(instance)
        }
    }

    private func loadFromStore() {
        do {
            let fetchedTasks = try repository.fetchTasks()
            let fetchedInstances = try repository.fetchInstances(in: storageWindow(anchor: nowProvider()))
            tasks = fetchedTasks
            instances = fetchedInstances.sorted { $0.plannedStart < $1.plannedStart }

            appState = appStateStore.load()
            pruneHistory()
            pruneCalendarLinks(validInstanceIDs: Set(instances.map(\.instanceId)))
            pruneRepeatSettings(validTaskIDs: Set(tasks.map(\.id)))
            publishAppState()
            refreshConflicts()

            if tasks.isEmpty, explanations.isEmpty {
                explanations = ["No tasks yet. Tap + to add your first task."]
            }
        } catch {
            tasks = []
            instances = []
            conflicts = []
            explanations = ["Failed to load local data: \(error.localizedDescription)"]
        }
    }

    private func publishAppState() {
        smartLists = appState.smartLists.sorted { $0.createdAt < $1.createdAt }
        taskHistory = orderedHistory(from: appState.history)
        exportedInstanceIDs = Set(appState.calendarLinks.map(\.instanceId))
    }

    private func orderedHistory(from history: [TaskHistoryRecord]) -> [TaskHistoryRecord] {
        sortHistoryRecords(history)
    }

    private func updateHistoryForInstance(instanceId: UUID, startedAt: Date?, endedAt: Date?) {
        guard let instance = instances.first(where: { $0.instanceId == instanceId }) else { return }
        updateHistoryForTask(taskID: instance.taskId, startedAt: startedAt, endedAt: endedAt)
    }

    private func updateHistoryForTask(taskID: UUID, startedAt: Date?, endedAt: Date?) {
        if let linkedHistoryID = appState.links.first(where: { $0.taskId == taskID })?.historyId {
            updateHistory(recordID: linkedHistoryID, startedAt: startedAt, endedAt: endedAt, touchUsedAt: true)
            return
        }

        guard let task = tasks.first(where: { $0.id == taskID }) else { return }
        if let record = historyRecord(matchingTitle: task.title) {
            upsertLink(taskID: taskID, historyID: record.id)
            updateHistory(recordID: record.id, startedAt: startedAt, endedAt: endedAt, touchUsedAt: true)
        } else {
            let created = TaskHistoryRecord(
                title: task.title,
                defaultDurationMinutes: task.defaultEstimateMinutes,
                prePromptMinutes: task.prePromptMinutes,
                isMovable: task.isMovable,
                note: "",
                listId: task.categoryId,
                createdAt: nowProvider(),
                startedAt: startedAt,
                endedAt: endedAt,
                lastUsedAt: nowProvider(),
                isPinned: false
            )
            appState.history.append(created)
            upsertLink(taskID: taskID, historyID: created.id)
            saveAppState()
            publishAppState()
        }
    }

    private func updateHistory(
        recordID: UUID,
        startedAt: Date?,
        endedAt: Date?,
        touchUsedAt: Bool,
        incrementUsageCount: Bool = false
    ) {
        guard let index = appState.history.firstIndex(where: { $0.id == recordID }) else { return }
        if let startedAt {
            appState.history[index].startedAt = startedAt
        }
        if let endedAt {
            appState.history[index].endedAt = endedAt
        }
        if touchUsedAt {
            appState.history[index].lastUsedAt = nowProvider()
        }
        if incrementUsageCount {
            appState.history[index].usageCount += 1
        }
        if
            let startedAt = appState.history[index].startedAt,
            let endedAt = appState.history[index].endedAt,
            endedAt > startedAt
        {
            let actualDuration = max(1, Int(endedAt.timeIntervalSince(startedAt) / 60))
            appState.history[index].defaultDurationMinutes = actualDuration
        }
        saveAppState()
        publishAppState()
    }

    private func updateHistoryDurationForTask(taskID: UUID, durationMinutes: Int) {
        let safeDuration = max(1, durationMinutes)

        if let linkedHistoryID = appState.links.first(where: { $0.taskId == taskID })?.historyId,
           let index = appState.history.firstIndex(where: { $0.id == linkedHistoryID }) {
            appState.history[index].defaultDurationMinutes = safeDuration
            appState.history[index].lastUsedAt = nowProvider()
            saveAppState()
            publishAppState()
            return
        }

        guard let task = tasks.first(where: { $0.id == taskID }),
              let index = appState.history.firstIndex(where: { normalizedHistoryKey($0.title) == normalizedHistoryKey(task.title) })
        else { return }

        appState.history[index].defaultDurationMinutes = safeDuration
        appState.history[index].lastUsedAt = nowProvider()
        upsertLink(taskID: taskID, historyID: appState.history[index].id)
        saveAppState()
        publishAppState()
    }

    private func upsertHistoryMetadataForTask(
        taskID: UUID,
        title: String,
        note: String,
        listID: UUID?,
        durationMinutes: Int,
        prePromptMinutes: Int,
        isMovable: Bool
    ) {
        let safeDuration = max(1, durationMinutes)
        let safePrePrompt = max(0, prePromptMinutes)

        if let linkedHistoryID = appState.links.first(where: { $0.taskId == taskID })?.historyId,
           let index = appState.history.firstIndex(where: { $0.id == linkedHistoryID }) {
            appState.history[index].title = title
            appState.history[index].note = note
            appState.history[index].listId = listID
            appState.history[index].defaultDurationMinutes = safeDuration
            appState.history[index].prePromptMinutes = safePrePrompt
            appState.history[index].isMovable = isMovable
            appState.history[index].lastUsedAt = nowProvider()
            saveAppState()
            publishAppState()
            return
        }

        if let index = appState.history.firstIndex(where: { normalizedHistoryKey($0.title) == normalizedHistoryKey(title) }) {
            appState.history[index].title = title
            appState.history[index].note = note
            appState.history[index].listId = listID
            appState.history[index].defaultDurationMinutes = safeDuration
            appState.history[index].prePromptMinutes = safePrePrompt
            appState.history[index].isMovable = isMovable
            appState.history[index].lastUsedAt = nowProvider()
            upsertLink(taskID: taskID, historyID: appState.history[index].id)
            saveAppState()
            publishAppState()
            return
        }

        let created = TaskHistoryRecord(
            title: title,
            defaultDurationMinutes: safeDuration,
            prePromptMinutes: safePrePrompt,
            isMovable: isMovable,
            note: note,
            listId: listID,
            createdAt: nowProvider(),
            lastUsedAt: nowProvider()
        )
        appState.history.append(created)
        upsertLink(taskID: taskID, historyID: created.id)
        saveAppState()
        publishAppState()
    }

    private func upsertLink(taskID: UUID, historyID: UUID) {
        if let index = appState.links.firstIndex(where: { $0.taskId == taskID }) {
            appState.links[index].historyId = historyID
        } else {
            appState.links.append(TaskHistoryLink(taskId: taskID, historyId: historyID))
        }
    }

    private func upsertRepeatSetting(taskID: UUID, rule: TaskRepeatRule) {
        if rule == .never {
            appState.repeatSettings.removeAll { $0.taskId == taskID }
            return
        }

        if let index = appState.repeatSettings.firstIndex(where: { $0.taskId == taskID }) {
            appState.repeatSettings[index].rule = rule
            appState.repeatSettings[index].updatedAt = nowProvider()
        } else {
            appState.repeatSettings.append(
                TaskRepeatSettingRecord(taskId: taskID, rule: rule, updatedAt: nowProvider())
            )
        }
    }

    private func repeatRule(for task: Task, referenceDate: Date) -> TaskRepeatRule {
        if let stored = appState.repeatSettings.first(where: { $0.taskId == task.id }) {
            return stored.rule
        }
        return repeatRule(from: task.recurrence, referenceDate: referenceDate)
    }

    private func recurrence(from rule: TaskRepeatRule, referenceDate: Date) -> Recurrence {
        switch rule {
        case .never, .everyMonth, .everyYear:
            return .none
        case .everyDay:
            return .daily
        case .everyWeek, .every2Weeks:
            return .weekly(days: [weekday(from: referenceDate)])
        case .custom(let custom):
            switch custom.frequency {
            case .weekly:
                return .weekly(days: custom.weekdays.isEmpty ? [weekday(from: referenceDate)] : custom.weekdays)
            case .monthly:
                return .none
            }
        }
    }

    private func repeatRule(from recurrence: Recurrence, referenceDate: Date) -> TaskRepeatRule {
        switch recurrence {
        case .none:
            return .never
        case .daily:
            return .everyDay
        case .weekly(let days):
            let normalizedDays = days.isEmpty ? [weekday(from: referenceDate)] : Array(days)
            let selected = Set(normalizedDays)
            if selected == [weekday(from: referenceDate)] {
                return .everyWeek
            }
            return .custom(
                TaskRepeatCustomRule(
                    frequency: .weekly,
                    interval: 1,
                    weekdays: selected
                )
            )
        }
    }

    private func weekday(from date: Date) -> Weekday {
        let value = calendar.component(.weekday, from: date)
        switch value {
        case 2: return .monday
        case 3: return .tuesday
        case 4: return .wednesday
        case 5: return .thursday
        case 6: return .friday
        case 7: return .saturday
        default: return .sunday
        }
    }

    private func pruneHistory() {
        var selectedByKey: [String: TaskHistoryRecord] = [:]
        var replacementMap: [UUID: UUID] = [:]

        for record in appState.history {
            let key = normalizedHistoryKey(record.title)
            if let existing = selectedByKey[key] {
                if record.referenceDate > existing.referenceDate {
                    var merged = record
                    merged.usageCount = record.usageCount + existing.usageCount
                    merged.isPinned = record.isPinned || existing.isPinned
                    selectedByKey[key] = merged
                    replacementMap[existing.id] = record.id
                } else {
                    var merged = existing
                    merged.usageCount = existing.usageCount + record.usageCount
                    merged.isPinned = existing.isPinned || record.isPinned
                    selectedByKey[key] = merged
                    replacementMap[record.id] = existing.id
                }
            } else {
                selectedByKey[key] = record
            }
        }

        if selectedByKey.count != appState.history.count {
            appState.history = Array(selectedByKey.values)
            for index in appState.links.indices {
                if let replacement = replacementMap[appState.links[index].historyId] {
                    appState.links[index].historyId = replacement
                }
            }
            appState.links = Dictionary(grouping: appState.links, by: \.taskId).compactMap { $0.value.last }
            appStateStore.save(appState)
        }
    }

    private func pruneCalendarLinks(validInstanceIDs: Set<UUID>) {
        let previousCount = appState.calendarLinks.count
        appState.calendarLinks.removeAll { !validInstanceIDs.contains($0.instanceId) }
        if appState.calendarLinks.count != previousCount {
            appStateStore.save(appState)
        }
    }

    private func pruneRepeatSettings(validTaskIDs: Set<UUID>) {
        let previousCount = appState.repeatSettings.count
        appState.repeatSettings.removeAll { !validTaskIDs.contains($0.taskId) }
        if appState.repeatSettings.count != previousCount {
            appStateStore.save(appState)
        }
    }

    private func dayInterval(containing day: Date) -> DateInterval {
        let dayStart = calendar.startOfDay(for: day)
        let nextDay = calendar.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart.addingTimeInterval(86_400)
        return DateInterval(start: dayStart, end: nextDay)
    }

    private func normalizeScheduleForDay(containing day: Date) throws {
        let interval = dayInterval(containing: day)
        let sameDayInstances = try repository.fetchInstances(in: interval)
        let activeInstances = sameDayInstances
            .filter { $0.status != .done }
            .sorted {
                if $0.plannedStart == $1.plannedStart {
                    return $0.plannedEnd < $1.plannedEnd
                }
                return $0.plannedStart < $1.plannedStart
            }

        var cursorEnd: Date?
        for instance in activeInstances {
            var updated = instance
            let durationMinutes = max(1, instance.plannedDurationMinutes())

            if let cursorEnd, updated.plannedStart < cursorEnd {
                updated.plannedStart = cursorEnd
                updated.plannedEnd = cursorEnd.addingTimeInterval(TimeInterval(durationMinutes * 60))
            }

            if updated != instance {
                try repository.upsertInstance(updated)
            }

            cursorEnd = max(cursorEnd ?? updated.plannedEnd, updated.plannedEnd)
        }
    }

    private func shiftFollowingInstances(afterPrioritized prioritized: TaskInstance) throws {
        let interval = dayInterval(containing: prioritized.plannedStart)
        let sameDayInstances = try repository.fetchInstances(in: interval)
            .filter { $0.status != .done && $0.instanceId != prioritized.instanceId }
            .sorted {
                if $0.plannedStart == $1.plannedStart {
                    return $0.plannedEnd < $1.plannedEnd
                }
                return $0.plannedStart < $1.plannedStart
            }

        var cursor = prioritized.plannedEnd
        for instance in sameDayInstances {
            var updated = instance
            let durationMinutes = max(1, instance.plannedDurationMinutes())

            if updated.plannedEnd <= prioritized.plannedStart {
                continue
            }

            if updated.plannedStart < cursor {
                updated.plannedStart = cursor
                updated.plannedEnd = cursor.addingTimeInterval(TimeInterval(durationMinutes * 60))
                try repository.upsertInstance(updated)
            }

            cursor = max(cursor, updated.plannedEnd)
        }
    }

    private func historyRecord(matchingTitle title: String) -> TaskHistoryRecord? {
        let key = normalizedHistoryKey(title)
        return appState.history.first { normalizedHistoryKey($0.title) == key }
    }

    private func normalizedHistoryKey(_ title: String) -> String {
        title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private func sortHistoryRecords(_ records: [TaskHistoryRecord]) -> [TaskHistoryRecord] {
        records.sorted {
            if $0.usageCount != $1.usageCount {
                return $0.usageCount > $1.usageCount
            }
            if $0.isPinned != $1.isPinned {
                return $0.isPinned && !$1.isPinned
            }
            return $0.referenceDate > $1.referenceDate
        }
    }

    private func summaryEvaluation(for errorPercentage: Double, hasCompletedTasks: Bool) -> String {
        guard hasCompletedTasks else { return "今日暂无已完成任务，继续保持" }
        if errorPercentage < 0 {
            return "恐怖的效率机器，给你一朵小红花"
        }
        if errorPercentage <= 10 {
            return "计划的严格执行者，保持节奏，继续加油"
        }
        if errorPercentage <= 30 {
            return "不错的计划以及执行，请持续优化"
        }
        return "现实和理想差距过大，请保持耐心，继续优化"
    }

    private func completionFeedbackMessage(plannedEnd: Date, actualEnd: Date) -> String {
        let deltaMinutes = Int(abs(actualEnd.timeIntervalSince(plannedEnd)) / 60)
        if actualEnd <= plannedEnd {
            let phrase = nextPhrase(from: PhraseLibrary.praise, last: &lastPraisePhrase)
            return "你比计划提前了\(deltaMinutes)分钟，\(phrase)"
        } else {
            let phrase = nextPhrase(from: PhraseLibrary.encouragement, last: &lastEncouragementPhrase)
            return "你比计划晚了\(deltaMinutes)分钟，\(phrase)"
        }
    }

    private func nextPhrase(from bank: [String], last: inout String?) -> String {
        guard !bank.isEmpty else { return "继续保持" }
        guard bank.count > 1 else {
            last = bank[0]
            return bank[0]
        }

        var candidate = bank.randomElement() ?? bank[0]
        while candidate == last {
            candidate = bank.randomElement() ?? bank[0]
        }
        last = candidate
        return candidate
    }

    private func nextPendingInstance(after time: Date, excluding instanceID: UUID) -> TaskInstance? {
        sortedInstances.first {
            $0.instanceId != instanceID &&
            $0.status != .done &&
            $0.plannedEnd >= time
        }
    }

    private func restFiveMinutesBeforeNextTask(instanceID: UUID) {
        guard let current = instances.first(where: { $0.instanceId == instanceID }) else { return }
        guard current.status != .done else { return }

        let now = stripSeconds(from: nowProvider())
        var updated = current
        let durationMinutes = max(1, current.plannedDurationMinutes())
        updated.prePromptMinutes = 0
        updated.plannedStart = calendar.date(byAdding: .minute, value: 5, to: now) ?? now.addingTimeInterval(5 * 60)
        updated.plannedEnd = updated.plannedStart.addingTimeInterval(TimeInterval(durationMinutes * 60))

        do {
            try repository.upsertInstance(updated)
            try shiftFollowingInstances(afterPrioritized: updated)
            loadFromStore()
            prependExplanation("Next task delayed by 5 minutes.")
            syncNotificationsAfterDataChange()
            syncCalendarForInstances(instances(on: updated.plannedStart))
        } catch {
            prependExplanation("Failed to apply 5-minute rest: \(error.localizedDescription)")
        }
    }

#if canImport(AVFoundation)
    private func speakCompletionFeedback(_ message: String) {
        let utterance = AVSpeechUtterance(string: message)
        if let voice = AVSpeechSynthesisVoice(language: "zh-CN") {
            utterance.voice = voice
        }
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        utterance.pitchMultiplier = 1.0
        speechSynthesizer.speak(utterance)
    }
#else
    private func speakCompletionFeedback(_ message: String) {}
#endif

    private func stripSeconds(from date: Date) -> Date {
        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return calendar.date(from: components) ?? date
    }

    private func roundUpToFiveMinutes(_ date: Date) -> Date {
        let minute = calendar.component(.minute, from: date)
        let remainder = minute % 5
        if remainder == 0 {
            return date
        }
        let delta = 5 - remainder
        return calendar.date(byAdding: .minute, value: delta, to: date) ?? date
    }

    private func saveAppState() {
        pruneHistory()
        appStateStore.save(appState)
    }

    private func refreshConflicts() {
        conflicts = scheduler.detectOverlaps(instances: instances, busy: [])
    }

    private func prependExplanation(_ message: String) {
        explanations.insert(message, at: 0)
        if explanations.count > 10 {
            explanations = Array(explanations.prefix(10))
        }
    }

#if canImport(UserNotifications)
    private func syncNotificationsAfterDataChange() {
        guard notificationsAuthorized else { return }
        _Concurrency.Task { [weak self] in
            guard let self else { return }
            await self.scheduleNotifications()
        }
    }

    private func scheduleNotifications() async {
        let planner = NotificationPlanner()
        let requests = planner.buildRequests(
            instances: sortedInstances,
            now: nowProvider(),
            settings: NotificationPlannerSettings(
                includeHardOverdueReminder: true,
                category: "PLANNER_ACTIONS",
                actionsKey: "start,snooze10,snooze30,openApp",
                defaultTitle: "Planner Reminder"
            )
        )

        do {
            try await notificationManager.schedule(requests: requests)
            scheduledNotificationCount = requests.count
        } catch {
            prependExplanation("Failed to schedule notifications: \(error.localizedDescription)")
        }
    }
#else
    private func syncNotificationsAfterDataChange() {}
#endif

#if canImport(EventKit)
    private func syncCalendarForInstances(_ instancesToSync: [TaskInstance]) {
        guard !instancesToSync.isEmpty else { return }

        let syncPayload = instancesToSync.map { instance in
            let task = tasks.first(where: { $0.id == instance.taskId })
            return (
                instance: instance,
                title: task?.title ?? "Untitled Task",
                calendarTitle: calendarTitle(for: task),
                repeatRule: task.map { repeatRule(for: $0, referenceDate: instance.plannedStart) } ?? .never
            )
        }

        _Concurrency.Task { @MainActor [weak self] in
            guard let self else { return }

            let granted = await self.calendarSyncManager.requestAccessIfNeeded()
            guard granted else {
                if !self.explanations.contains(where: { $0.contains("Calendar permission denied") }) {
                    self.prependExplanation("Calendar permission denied. Automatic calendar sync is paused.")
                }
                return
            }

            var didUpdateLinks = false
            for item in syncPayload {
                do {
                    let existingID = self.calendarEventIdentifier(for: item.instance.instanceId)
                    if let savedEventID = try await self.calendarSyncManager.upsertEvent(
                        for: item.instance,
                        taskTitle: item.title,
                        existingEventIdentifier: existingID,
                        calendarTitle: item.calendarTitle,
                        repeatRule: item.repeatRule
                    ) {
                        if existingID != savedEventID {
                            self.upsertCalendarLink(instanceID: item.instance.instanceId, eventIdentifier: savedEventID)
                            didUpdateLinks = true
                        } else if existingID == nil {
                            self.upsertCalendarLink(instanceID: item.instance.instanceId, eventIdentifier: savedEventID)
                            didUpdateLinks = true
                        }
                        self.exportedInstanceIDs.insert(item.instance.instanceId)
                    }
                } catch {
                    self.prependExplanation("Calendar sync failed for \"\(item.title)\": \(error.localizedDescription)")
                }
            }

            if didUpdateLinks {
                self.saveAppState()
                self.publishAppState()
            }
        }
    }

    private func calendarPullWindow(anchor: Date) -> DateInterval {
        let start = calendar.date(byAdding: .day, value: -14, to: anchor) ?? anchor.addingTimeInterval(-14 * 86_400)
        let end = calendar.date(byAdding: .day, value: 120, to: anchor) ?? anchor.addingTimeInterval(120 * 86_400)
        return DateInterval(start: start, end: end)
    }

    private func filterSnapshotsForReverseSync(_ snapshots: [CalendarEventSnapshot], force: Bool) -> [CalendarEventSnapshot] {
        let linkedEventIDs = Set(appState.calendarLinks.map(\.eventIdentifier))

        return snapshots.filter { snapshot in
            guard shouldImportCalendarSnapshot(snapshot, linkedEventIDs: linkedEventIDs) else { return false }

            guard !force, let lastCalendarPullAt else { return true }
            if linkedEventIDs.contains(snapshot.id) {
                return true
            }

            let modifiedAt = snapshot.lastModifiedDate ?? snapshot.startDate
            return modifiedAt >= lastCalendarPullAt
        }
    }

    private func shouldImportCalendarSnapshot(_ snapshot: CalendarEventSnapshot, linkedEventIDs: Set<String>) -> Bool {
        let durationMinutes = Int(snapshot.endDate.timeIntervalSince(snapshot.startDate) / 60)
        guard durationMinutes > 0, durationMinutes <= 720 else { return false }

        if linkedEventIDs.contains(snapshot.id) {
            return true
        }
        if snapshot.notes.contains("PlannerApp Auto Synced") {
            return true
        }
        if snapshot.isAllDay {
            return false
        }

        let normalizedCalendar = normalizeCalendarName(snapshot.calendarTitle)
        if isPersonalCalendarName(normalizedCalendar) {
            return true
        }

        return smartLists.contains { normalizeCalendarName($0.name) == normalizedCalendar }
    }

    private func applyReverseCalendarSnapshots(_ snapshots: [CalendarEventSnapshot]) throws -> Int {
        guard !snapshots.isEmpty else { return 0 }

        var changedCount = 0
        var affectedDays: Set<Date> = []

        for snapshot in snapshots.sorted(by: { $0.startDate < $1.startDate }) {
            let title = strippedTaskTitle(from: snapshot.title)
            guard !title.isEmpty else { continue }

            let normalizedStart = stripSeconds(from: snapshot.startDate)
            var normalizedEnd = stripSeconds(from: snapshot.endDate)
            if normalizedEnd <= normalizedStart {
                normalizedEnd = normalizedStart.addingTimeInterval(5 * 60)
            }

            let durationMinutes = max(1, Int(normalizedEnd.timeIntervalSince(normalizedStart) / 60))
            let listID = listIDForCalendarTitle(snapshot.calendarTitle)
            let importedStatus = statusFromCalendarTitle(snapshot.title, fallback: .planned)
            let repeatRule = snapshot.repeatRule

            if let existingInstance = matchedInstance(for: snapshot) {
                guard let existingTask = tasks.first(where: { $0.id == existingInstance.taskId }) else { continue }

                var updatedTask = existingTask
                updatedTask.title = title
                updatedTask.categoryId = listID
                updatedTask.defaultEstimateMinutes = durationMinutes
                updatedTask.recurrence = recurrence(from: repeatRule, referenceDate: normalizedStart)

                var updatedInstance = existingInstance
                updatedInstance.plannedStart = normalizedStart
                updatedInstance.plannedEnd = normalizedEnd
                updatedInstance.status = statusFromCalendarTitle(snapshot.title, fallback: existingInstance.status)

                if updatedTask != existingTask {
                    try repository.upsertTask(updatedTask)
                    changedCount += 1
                }
                if updatedInstance != existingInstance {
                    try repository.upsertInstance(updatedInstance)
                    changedCount += 1
                }

                upsertCalendarLink(instanceID: updatedInstance.instanceId, eventIdentifier: snapshot.id)
                upsertHistoryMetadataForTask(
                    taskID: updatedTask.id,
                    title: title,
                    note: snapshot.notes,
                    listID: listID,
                    durationMinutes: durationMinutes,
                    prePromptMinutes: updatedTask.prePromptMinutes,
                    isMovable: updatedTask.isMovable
                )
                upsertRepeatSetting(taskID: updatedTask.id, rule: repeatRule)
            } else {
                let task = Task(
                    title: title,
                    categoryId: listID,
                    defaultEstimateMinutes: durationMinutes,
                    isMovable: true,
                    isSplittable: false,
                    prePromptMinutes: 10,
                    hardOverdueMinutes: 120,
                    recurrence: recurrence(from: repeatRule, referenceDate: normalizedStart)
                )
                let instance = TaskInstance(
                    taskId: task.id,
                    plannedStart: normalizedStart,
                    plannedEnd: normalizedEnd,
                    status: importedStatus,
                    prePromptMinutes: 10,
                    hardOverdueMinutes: 120
                )
                try repository.upsertTask(task)
                try repository.upsertInstance(instance)
                upsertCalendarLink(instanceID: instance.instanceId, eventIdentifier: snapshot.id)
                upsertHistoryMetadataForTask(
                    taskID: task.id,
                    title: title,
                    note: snapshot.notes,
                    listID: listID,
                    durationMinutes: durationMinutes,
                    prePromptMinutes: 10,
                    isMovable: true
                )
                upsertRepeatSetting(taskID: task.id, rule: repeatRule)
                changedCount += 1
            }

            affectedDays.insert(calendar.startOfDay(for: normalizedStart))
        }

        for day in affectedDays {
            try normalizeScheduleForDay(containing: day)
        }

        if changedCount > 0 {
            saveAppState()
            publishAppState()
        }

        return changedCount
    }

    private func matchedInstance(for snapshot: CalendarEventSnapshot) -> TaskInstance? {
        if let linkedID = appState.calendarLinks.first(where: { $0.eventIdentifier == snapshot.id })?.instanceId {
            return instances.first(where: { $0.instanceId == linkedID })
        }

        if let noteInstanceID = parseInstanceID(from: snapshot.notes) {
            return instances.first(where: { $0.instanceId == noteInstanceID })
        }
        return nil
    }

    private func parseInstanceID(from notes: String) -> UUID? {
        for line in notes.components(separatedBy: .newlines) {
            guard line.hasPrefix("instanceId=") else { continue }
            let rawID = String(line.dropFirst("instanceId=".count))
            if let uuid = UUID(uuidString: rawID) {
                return uuid
            }
        }
        return nil
    }

    private func strippedTaskTitle(from rawTitle: String) -> String {
        var title = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if title.hasPrefix("✓") {
            title = String(title.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return title
    }

    private func statusFromCalendarTitle(_ rawTitle: String, fallback: TaskInstanceStatus) -> TaskInstanceStatus {
        let trimmed = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("✓") {
            return .done
        }
        if fallback == .done {
            return .planned
        }
        return fallback
    }

    private func listIDForCalendarTitle(_ rawTitle: String) -> UUID? {
        let normalized = normalizeCalendarName(rawTitle)
        if isPersonalCalendarName(normalized) {
            return nil
        }

        if let existing = smartLists.first(where: { normalizeCalendarName($0.name) == normalized }) {
            return existing.id
        }
        return ensureSmartListForCalendarTitle(rawTitle)?.id
    }

    private func ensureSmartListForCalendarTitle(_ rawTitle: String) -> SmartTaskList? {
        let cleaned = rawTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return nil }
        if isPersonalCalendarName(cleaned) {
            return nil
        }

        if let existing = appState.smartLists.first(where: { normalizeCalendarName($0.name) == normalizeCalendarName(cleaned) }) {
            return existing
        }

        let newList = SmartTaskList(
            name: cleaned,
            note: "Imported from Calendar",
            colorHex: nextAvailableTaskSetColorHex()
        )
        appState.smartLists.append(newList)
        saveAppState()
        publishAppState()
        return newList
    }

    private func nextAvailableTaskSetColorHex() -> String {
        let palette = [
            "#4F46E5", "#E11D48", "#16A34A", "#F59E0B",
            "#0EA5E9", "#8B5CF6", "#10B981", "#EF4444"
        ]
        let used = Set(appState.smartLists.map { $0.colorHex.uppercased() })
        if let firstAvailable = palette.first(where: { !used.contains($0.uppercased()) }) {
            return firstAvailable
        }
        return palette[0]
    }

    private func isPersonalCalendarName(_ name: String) -> Bool {
        let normalized = normalizeCalendarName(name)
        return normalized == "个人" || normalized == "personal"
    }

    private func normalizeCalendarName(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private func calendarTitle(for task: Task?) -> String {
        guard let task else { return "个人" }
        guard let listID = task.categoryId else { return "个人" }
        return smartList(by: listID)?.name ?? "个人"
    }

    private func calendarEventIdentifier(for instanceID: UUID) -> String? {
        appState.calendarLinks.first(where: { $0.instanceId == instanceID })?.eventIdentifier
    }

    private func upsertCalendarLink(instanceID: UUID, eventIdentifier: String) {
        if let index = appState.calendarLinks.firstIndex(where: { $0.instanceId == instanceID }) {
            appState.calendarLinks[index].eventIdentifier = eventIdentifier
        } else {
            appState.calendarLinks.append(
                CalendarEventLink(instanceId: instanceID, eventIdentifier: eventIdentifier)
            )
        }
    }
#else
    private func syncCalendarForInstances(_ instancesToSync: [TaskInstance]) {}
#endif

    private func storageWindow(anchor: Date) -> DateInterval {
        let start = calendar.date(byAdding: .day, value: -180, to: anchor) ?? anchor.addingTimeInterval(-180 * 86_400)
        let end = calendar.date(byAdding: .day, value: 365, to: anchor) ?? anchor.addingTimeInterval(365 * 86_400)
        return DateInterval(start: start, end: end)
    }

    private static func makeDefaultRepository() -> PlannerRepository {
        do {
            let fileManager = FileManager.default
            let baseDirectory = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? fileManager.temporaryDirectory
            let appDirectory = baseDirectory.appendingPathComponent("PlannerApp", isDirectory: true)
            try fileManager.createDirectory(at: appDirectory, withIntermediateDirectories: true)
            let storeURL = appDirectory.appendingPathComponent("planner_store.json")
            return try FilePlannerRepository(fileURL: storeURL)
        } catch {
            return InMemoryPlannerRepository()
        }
    }

    private static func makeDefaultAppStateStore() -> AppStateStore {
        let fileManager = FileManager.default
        let baseDirectory = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first ?? fileManager.temporaryDirectory
        let appDirectory = baseDirectory.appendingPathComponent("PlannerApp", isDirectory: true)
        let fileURL = appDirectory.appendingPathComponent("planner_app_state.json")
        return AppStateStore(fileURL: fileURL)
    }

    private static func makeCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.current
        return calendar
    }
}

#if canImport(UserNotifications)
private extension UNAuthorizationStatus {
    var allowsScheduling: Bool {
        switch self {
        case .authorized, .provisional, .ephemeral:
            return true
        case .denied, .notDetermined:
            return false
        @unknown default:
            return false
        }
    }
}
#endif
#endif
