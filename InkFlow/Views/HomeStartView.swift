import SwiftUI

struct NewNoteSheetView: View {
    @Environment(\.dismiss) private var dismiss
    let subjects: [Subject]
    let defaultSubjectId: UUID?
    let onCreate: (String, UUID?, PaperTemplate, PaperColor) -> Void

    @State private var title: String = ""
    @State private var selectedSubjectId: UUID?
    @State private var selectedTemplate: PaperTemplate = .lined
    @State private var selectedColor: PaperColor = .white

    var body: some View {
        NavigationStack {
            Form {
                Section("Thông tin tài liệu") {
                    TextField("Tên tài liệu (để trống sẽ tự đặt theo ngày giờ)", text: $title)

                    Picker("Môn học / Thư mục", selection: $selectedSubjectId) {
                        Text("Chưa phân loại").tag(UUID?.none)
                        ForEach(subjects) { subject in
                            Text(subject.name).tag(Optional(subject.id))
                        }
                    }
                }

                Section("Màu nền giấy") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(PaperColor.allCases) { color in
                                VStack(spacing: 6) {
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(color.swiftUIColor)
                                        .frame(width: 52, height: 38)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10)
                                                .strokeBorder(
                                                    selectedColor == color ? Color.blue : Color.gray.opacity(0.35),
                                                    lineWidth: selectedColor == color ? 2.5 : 1
                                                )
                                        )
                                    Text(color.displayName)
                                        .font(.caption2.weight(selectedColor == color ? .bold : .regular))
                                        .foregroundStyle(selectedColor == color ? .blue : .secondary)
                                }
                                .onTapGesture { selectedColor = color }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("Loại giấy Take Note (\(PaperTemplate.allCases.count) mẫu)") {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        ForEach(PaperTemplate.allCases) { tpl in
                            Button {
                                selectedTemplate = tpl
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: tpl.systemImage)
                                        .frame(width: 20)
                                    Text(tpl.displayName)
                                        .font(.subheadline.weight(.medium))
                                        .lineLimit(1)
                                    Spacer()
                                    if selectedTemplate == tpl {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(.blue)
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .background(
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(selectedTemplate == tpl ? Color.blue.opacity(0.14) : Color(.secondarySystemFill))
                                )
                                .foregroundStyle(selectedTemplate == tpl ? .blue : .primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle("Tạo tài liệu mới")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                selectedSubjectId = defaultSubjectId
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Tạo & Viết ngay") {
                        onCreate(title, selectedSubjectId, selectedTemplate, selectedColor)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}

struct HomeStartView: View {
    @EnvironmentObject private var store: NoteStore
    let onOpenNote: (UUID) -> Void
    let onImportPDF: () -> Void
    let onOpenLibrary: () -> Void
    let onCreateCustomNote: () -> Void

    @State private var searchText: String = ""

    private var recentNotes: [NoteItem] {
        let sorted = store.notes.sorted { $0.updatedAt > $1.updatedAt }
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if query.isEmpty { return sorted }
        return sorted.filter { $0.title.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    // Header Banner
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("InkFlow")
                                .font(.largeTitle.weight(.bold))
                            Text("Chọn tài liệu để tiếp tục, nhập PDF take note hoặc tạo trang viết mới")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(action: onOpenLibrary) {
                            Label("Thư viện & Môn học", systemImage: "folder.fill")
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(Color(.secondarySystemFill))
                                .clipShape(Capsule())
                        }
                    }

                    // 3 Primary Action Cards
                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: 16),
                            GridItem(.flexible(), spacing: 16),
                            GridItem(.flexible(), spacing: 16)
                        ],
                        spacing: 16
                    ) {
                        quickActionCard(
                            title: "Tạo tài liệu mới",
                            subtitle: "11 mẫu giấy take note & 7 màu nền",
                            icon: "square.and.pencil",
                            gradient: [Color.blue, Color.indigo],
                            action: onCreateCustomNote
                        )

                        quickActionCard(
                            title: "Take Note PDF",
                            subtitle: "Nhập file PDF từ Tệp để viết trực tiếp",
                            icon: "doc.richtext.fill",
                            gradient: [Color.red, Color.orange],
                            action: onImportPDF
                        )

                        quickActionCard(
                            title: "Mở Thư viện",
                            subtitle: "\(store.subjects.count) môn học • \(store.notes.count) tài liệu",
                            icon: "books.vertical.fill",
                            gradient: [Color.teal, Color.blue],
                            action: onOpenLibrary
                        )
                    }

                    // Quick Create by Popular Paper Templates
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Tạo nhanh theo loại giấy")
                            .font(.headline)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                quickTemplateChip(.cornell, color: .white)
                                quickTemplateChip(.lined, color: .cream)
                                quickTemplateChip(.grid, color: .white)
                                quickTemplateChip(.smallGrid, color: .white)
                                quickTemplateChip(.dotted, color: .dark)
                                quickTemplateChip(.twoColumn, color: .white)
                                quickTemplateChip(.checklist, color: .softMint)
                                quickTemplateChip(.dailyPlanner, color: .cream)
                            }
                        }
                    }

                    // Existing Documents Picker
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Text("Chọn tài liệu để làm việc (\(recentNotes.count))")
                                .font(.title3.weight(.bold))
                            Spacer()
                            if !store.notes.isEmpty {
                                Button("Xem tất cả →", action: onOpenLibrary)
                                    .font(.subheadline.weight(.medium))
                            }
                        }

                        if recentNotes.isEmpty {
                            VStack(spacing: 10) {
                                Image(systemName: "doc.badge.plus")
                                    .font(.system(size: 40))
                                    .foregroundStyle(.secondary)
                                Text("Chưa có tài liệu nào")
                                    .font(.headline)
                                Text("Bấm \"Tạo tài liệu mới\" hoặc \"Take Note PDF\" ở phía trên để bắt đầu.")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 36)
                            .background(Color(.secondarySystemGroupedBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                        } else {
                            LazyVGrid(
                                columns: [GridItem(.adaptive(minimum: 185, maximum: 230), spacing: 18)],
                                spacing: 20
                            ) {
                                ForEach(recentNotes) { note in
                                    NoteThumbnailCard(
                                        note: note,
                                        subject: store.subjects.first(where: { $0.id == note.subjectId }),
                                        thumbnail: store.loadThumbnail(for: note.id),
                                        onOpen: { onOpenNote(note.id) },
                                        onToggleFavorite: { store.toggleFavorite(noteId: note.id) }
                                    )
                                }
                            }
                        }
                    }
                }
                .padding(24)
            }
            .background(Color(.systemGroupedBackground))
            .searchable(text: $searchText, prompt: "Tìm nhanh tài liệu hoặc file PDF...")
        }
    }

    private func quickActionCard(
        title: String,
        subtitle: String,
        icon: String,
        gradient: [Color],
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: icon)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.22))
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                Text(title)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.88))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(
                LinearGradient(colors: gradient, startPoint: .topLeading, endPoint: .bottomTrailing)
            )
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .shadow(color: gradient.first?.opacity(0.25) ?? .clear, radius: 8, x: 0, y: 4)
        }
        .buttonStyle(.plain)
    }

    private func quickTemplateChip(_ template: PaperTemplate, color: PaperColor) -> some View {
        Button {
            let created = store.createNote(subjectId: nil, template: template, paperColor: color)
            onOpenNote(created.id)
        } label: {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 5)
                    .fill(color.swiftUIColor)
                    .frame(width: 22, height: 26)
                    .overlay(
                        RoundedRectangle(cornerRadius: 5)
                            .strokeBorder(Color.secondary.opacity(0.35), lineWidth: 1)
                    )
                    .overlay {
                        Image(systemName: template.systemImage)
                            .font(.system(size: 10))
                            .foregroundStyle(color.isDark ? .white : .blue)
                    }

                VStack(alignment: .leading, spacing: 1) {
                    Text(template.displayName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(color.displayName)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Color.secondary.opacity(0.15), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}
