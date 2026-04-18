#if canImport(SwiftUI)
import PlannerCore
import SwiftUI
struct SnoozePickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var minutes: Int
    let onConfirm: (Int) -> Void

    private let options = Array(stride(from: 5, through: 60, by: 5))

    init(initialMinutes: Int, onConfirm: @escaping (Int) -> Void) {
        _minutes = State(initialValue: min(60, max(5, initialMinutes)))
        self.onConfirm = onConfirm
    }

    var body: some View {
        NavigationStack {
            VStack {
                Picker("延后", selection: $minutes) {
                    ForEach(options, id: \.self) { value in
                        Text("延后 \(value) 分钟")
                            .font(.title2.weight(.bold))
                            .tag(value)
                    }
                }
                .pickerStyle(.wheel)
                .frame(maxHeight: 260)
            }
            .navigationTitle("选择延后时长")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("确定") {
                        onConfirm(minutes)
                        dismiss()
                    }
                }
            }
        }
    }
}

#endif
