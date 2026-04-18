#if canImport(SwiftUI)
import PlannerCore
import SwiftUI
struct OverviewPageView: View {
    @ObservedObject var viewModel: TodayViewModel
    @State private var monthAnchor = Date()
    @State private var selectedDay = Date()
    @State private var showAddTaskSheet = false
    @State private var initialStart = Date()

    private let calendar = Calendar.current

    private var monthTitle: String {
        monthAnchor.formatted(.dateTime.year().month(.wide))
    }

    private var gridDays: [Date?] {
        let monthStart = calendar.dateInterval(of: .month, for: monthAnchor)?.start ?? monthAnchor
        let daysCount = calendar.range(of: .day, in: .month, for: monthStart)?.count ?? 0

        let firstWeekday = calendar.firstWeekday
        let monthWeekday = calendar.component(.weekday, from: monthStart)
        let leadingEmpty = (monthWeekday - firstWeekday + 7) % 7

        var days: [Date?] = Array(repeating: nil, count: leadingEmpty)
        for index in 0..<daysCount {
            days.append(calendar.date(byAdding: .day, value: index, to: monthStart))
        }
        while days.count % 7 != 0 {
            days.append(nil)
        }
        return days
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button {
                    monthAnchor = calendar.date(byAdding: .month, value: -1, to: monthAnchor) ?? monthAnchor
                } label: {
                    Image(systemName: "chevron.left")
                }

                Spacer()
                Text(monthTitle)
                    .font(.title2.weight(.semibold))
                Spacer()

                Button {
                    monthAnchor = calendar.date(byAdding: .month, value: 1, to: monthAnchor) ?? monthAnchor
                } label: {
                    Image(systemName: "chevron.right")
                }
            }
            .padding(.horizontal)
            .padding(.top, 8)

            weekdayHeader
                .padding(.horizontal)
                .padding(.top, 8)

            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                    ForEach(Array(gridDays.enumerated()), id: \.offset) { _, day in
                        if let day {
                            dayCell(day)
                        } else {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color.clear)
                                .frame(minHeight: 84)
                        }
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 10)
            }

            Divider()

            List {
                Section(selectedDay.formatted(date: .abbreviated, time: .omitted)) {
                    let items = viewModel.instances(on: selectedDay)
                    if items.isEmpty {
                        Text("当天没有任务")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(items) { item in
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(Color(hex: viewModel.taskListColorHex(for: item)))
                                    .frame(width: 8, height: 8)
                                Text(item.plannedStart.formatted(date: .omitted, time: .shortened))
                                    .foregroundStyle(.secondary)
                                Text(viewModel.taskTitle(for: item))
                            }
                        }
                    }
                }
            }
            .frame(maxHeight: 260)
        }
        .navigationTitle("总览")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
#if canImport(EventKit)
                Button("从日历同步") {
                    viewModel.refreshFromCalendar(force: true)
                }
#endif
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    initialStart = viewModel.defaultStartForNewTask(from: dateAtNineAM(for: selectedDay))
                    showAddTaskSheet = true
                } label: {
                    Image(systemName: "plus")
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
    }

    private var weekdayHeader: some View {
        HStack(spacing: 0) {
            ForEach(calendar.shortStandaloneWeekdaySymbols, id: \.self) { symbol in
                Text(symbol)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    @ViewBuilder
    private func dayCell(_ day: Date) -> some View {
        let isToday = calendar.isDateInToday(day)
        let isSelected = calendar.isDate(day, inSameDayAs: selectedDay)
        let dayItems = viewModel.instances(on: day)

        Button {
            selectedDay = day
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(calendar.component(.day, from: day))")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(isToday ? .red : .primary)

                ForEach(Array(dayItems.prefix(2))) { item in
                    HStack(spacing: 3) {
                        Circle()
                            .fill(Color(hex: viewModel.taskListColorHex(for: item)))
                            .frame(width: 5, height: 5)
                        Text("\(item.plannedStart.formatted(date: .omitted, time: .shortened)) \(viewModel.taskTitle(for: item))")
                            .font(.caption2)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(6)
            .frame(maxWidth: .infinity, minHeight: 84, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(isSelected ? Color.accentColor.opacity(0.18) : Color.gray.opacity(0.12))
            )
        }
        .buttonStyle(.plain)
    }

    private func dateAtNineAM(for day: Date) -> Date {
        calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day
    }
}

#endif
