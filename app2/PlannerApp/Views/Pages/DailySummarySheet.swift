#if canImport(SwiftUI)
import PlannerCore
import SwiftUI
#if canImport(Charts)
import Charts
#endif
struct DailySummarySheet: View {
    @Environment(\.dismiss) private var dismiss
    let report: DailySummaryReport

    var body: some View {
        NavigationStack {
            List {
                Section("总体评价") {
                    Text(report.evaluation)
                        .font(.headline)
                    Text("预计总时长: \(report.totalEstimatedMinutes) 分钟")
                    Text("实际总时长: \(report.totalActualMinutes) 分钟")
                    Text(String(format: "误差: %.1f%%", report.totalErrorPercentage))
                }

#if canImport(Charts)
                if !report.slices.isEmpty {
                    Section("任务集时间占比（实际）") {
                        Chart(report.slices) { slice in
                            SectorMark(
                                angle: .value("分钟", slice.actualMinutes),
                                innerRadius: .ratio(0.52),
                                angularInset: 2
                            )
                            .foregroundStyle(by: .value("任务集", slice.listName))
                        }
                        .frame(height: 260)

                        ForEach(report.slices) { slice in
                            HStack {
                                Text(slice.listName)
                                Spacer()
                                Text(String(format: "%.1f%%", slice.percentage))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
#endif

                Section("任务集执行详情") {
                    if report.groups.isEmpty {
                        Text("今日暂无已完成任务")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(report.groups) { group in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(group.listName)
                                    .font(.headline)
                                Text("预计: \(group.estimatedMinutes) 分钟")
                                    .font(.subheadline)
                                Text("实际: \(group.actualMinutes) 分钟")
                                    .font(.subheadline)
                                Text(String(format: "误差: %.1f%%", group.errorPercentage))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
            .navigationTitle("每日总结")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}

#endif
