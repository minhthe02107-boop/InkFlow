import SwiftUI

struct NewSubjectSheet: View {
    @Environment(\.dismiss) private var dismiss
    let dividers: [DividerGroup]

    @State private var name: String = ""
    @State private var selectedDividerId: UUID? = nil
    @State private var selectedColor: String = SubjectPalette.colors[0]
    @State private var selectedIcon: String = SubjectPalette.icons[0]

    let onCreate: (String, UUID?, String, String) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section("Tên môn học / thư mục") {
                    TextField("Ví dụ: Toán cao cấp, Tiếng Anh...", text: $name)
                }

                if !dividers.isEmpty {
                    Section("Thuộc nhóm (Divider)") {
                        Picker("Nhóm", selection: $selectedDividerId) {
                            Text("Không thuộc nhóm nào").tag(UUID?.none)
                            ForEach(dividers) { divider in
                                Text(divider.name).tag(Optional(divider.id))
                            }
                        }
                    }
                }

                Section("Màu sắc") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 14) {
                        ForEach(SubjectPalette.colors, id: \.self) { hex in
                            Circle()
                                .fill(Color(hex: hex))
                                .frame(width: 38, height: 38)
                                .overlay {
                                    if selectedColor == hex {
                                        Circle()
                                            .strokeBorder(.white, lineWidth: 3)
                                            .padding(3)
                                    }
                                }
                                .onTapGesture {
                                    selectedColor = hex
                                }
                        }
                    }
                    .padding(.vertical, 6)
                }

                Section("Biểu tượng") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 14) {
                        ForEach(SubjectPalette.icons, id: \.self) { icon in
                            Image(systemName: icon)
                                .font(.title3)
                                .frame(width: 44, height: 44)
                                .background(
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(selectedIcon == icon ? Color(hex: selectedColor).opacity(0.2) : Color.secondary.opacity(0.1))
                                )
                                .foregroundStyle(selectedIcon == icon ? Color(hex: selectedColor) : .primary)
                                .onTapGesture {
                                    selectedIcon = icon
                                }
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
            .navigationTitle("Tạo môn học mới")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Tạo") {
                        onCreate(name, selectedDividerId, selectedColor, selectedIcon)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
