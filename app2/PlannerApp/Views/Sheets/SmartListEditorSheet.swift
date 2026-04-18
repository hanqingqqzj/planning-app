#if canImport(SwiftUI)
import PlannerCore
import SwiftUI
struct SmartListEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var note: String
    @State private var selectedColorHex: String

    let title: String
    let onSave: (String, String, String) -> Void

    private let colorChoices = [
        "#4F46E5", "#E11D48", "#16A34A", "#F59E0B",
        "#0EA5E9", "#8B5CF6", "#10B981", "#EF4444"
    ]

    init(
        title: String,
        initialName: String,
        initialNote: String,
        initialColorHex: String,
        onSave: @escaping (String, String, String) -> Void
    ) {
        self.title = title
        _name = State(initialValue: initialName)
        _note = State(initialValue: initialNote)
        _selectedColorHex = State(initialValue: initialColorHex)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("基础信息") {
                    TextField("名称", text: $name)
                    TextField("备注", text: $note, axis: .vertical)
                        .lineLimit(2...4)
                }

                Section("颜色") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 12) {
                        ForEach(colorChoices, id: \.self) { colorHex in
                            Button {
                                selectedColorHex = colorHex
                            } label: {
                                ZStack {
                                    Circle()
                                        .fill(Color(hex: colorHex))
                                        .frame(width: 30, height: 30)
                                    if selectedColorHex == colorHex {
                                        Image(systemName: "checkmark")
                                            .font(.caption.bold())
                                            .foregroundStyle(.white)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .navigationTitle(title)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        onSave(name, note, selectedColorHex)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

#endif
