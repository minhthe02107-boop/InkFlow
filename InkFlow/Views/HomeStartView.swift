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
    @State private var isSelectionMode: Bool = false
    @State private var selectedNoteIds: Set<UUID> = []
    @State private var showBulkDeleteConfirm: Bool = false

    private var recentNotes: [NoteItem] {
        let sorted = store.notes.sorted { $0.updatedAt > $1.updatedAt }
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if query.isEmpty { return sorted }
        return sorted.filter { $0.title.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    // Clean Minimal Header
                    HStack(alignment: .center, spacing: 14) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("InkFlow")
                                .font(.system(size: 32, weight: .bold, design: .rounded))
                            Text("\(store.notes.count) tài liệu • \(store.subjects.count) môn học")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Button(action: onOpenLibrary) {
                            Label("Thư viện", systemImage: "folder.fill")
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(Color(.secondarySystemGroupedBackground))
                                .clipShape(Capsule())
                                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
                        }

                        Button(action: onImportPDF) {
                            Label("Take Note PDF", systemImage: "doc.badge.arrow.up")
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(Color.red.opacity(0.12))
                                .foregroundStyle(.red)
                                .clipShape(Capsule())
                        }

                        Button(action: onCreateCustomNote) {
                            Label("Tạo mới", systemImage: "plus")
                                .font(.subheadline.weight(.bold))
                                .padding(.horizontal, 16)
                                .padding(.vertical, 9)
                                .background(Color.blue)
                                .foregroundStyle(.white)
                                .clipShape(Capsule())
                        }
                    }

                    // Compact Quick Templates Strip
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Mẫu giấy phổ biến")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)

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
                                quickTemplateChip(.weeklyPlanner, color: .softBlue)
                                quickTemplateChip(.isometric, color: .white)
                                quickTemplateChip(.musicSheet, color: .cream)
                                quickTemplateChip(.flashcards, color: .white)
                            }
                        }
                    }

                    // Documents Section Header + Multi-Select Controls
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 10) {
                            Text("Tài liệu của bạn")
                                .font(.title3.weight(.bold))

                            Spacer()

                            if isSelectionMode {
                                Button(selectedNoteIds.count == recentNotes.count ? "Bỏ chọn hết" : "Chọn tất cả") {
                                    if selectedNoteIds.count == recentNotes.count {
                                        selectedNoteIds.removeAll()
                                    } else {
                                        selectedNoteIds = Set(recentNotes.map { $0.id })
                                    }
                                }
                                .font(.subheadline.weight(.medium))

                                if !selectedNoteIds.isEmpty {
                                    Button(role: .destructive) {
                                        showBulkDeleteConfirm = true
                                    } label: {
                                        Label("Xóa (\(selectedNoteIds.count))", systemImage: "trash.fill")
                                            .font(.subheadline.weight(.semibold))
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 6)
                                            .background(Color.red)
                                            .foregroundStyle(.white)
                                            .clipShape(Capsule())
                                    }
                                }

                                Button("Xong") {
                                    withAnimation(.easeInOut(duration: 0.18)) {
                                        isSelectionMode = false
                                        selectedNoteIds.removeAll()
                                    }
                                }
                                .font(.subheadline.weight(.bold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Color(.secondarySystemFill))
                                .clipShape(Capsule())
                            } else {
                                if !recentNotes.isEmpty {
                                    Button {
                                        withAnimation(.easeInOut(duration: 0.18)) {
                                            isSelectionMode = true
                                            selectedNoteIds.removeAll()
                                        }
                                    } label: {
                                        Label("Chọn để xóa", systemImage: "checkmark.circle")
                                            .font(.subheadline.weight(.medium))
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 6)
                                            .background(Color(.secondarySystemGroupedBackground))
                                            .clipShape(Capsule())
                                    }
                                }
                            }
                        }

                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 180, maximum: 225), spacing: 18)],
                            spacing: 20
                        ) {
                            // Quick "+ Add Document" Tile
                            Button(action: onCreateCustomNote) {
                                VStack(spacing: 10) {
                                    Image(systemName: "plus.circle.fill")
                                        .font(.system(size: 38))
                                        .foregroundStyle(.blue)
                                    Text("Thêm tài liệu")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                }
                                .frame(height: 210)
                                .frame(maxWidth: .infinity)
                                .background(Color(.secondarySystemGroupedBackground))
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14)
                                        .strokeBorder(Color.blue.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                                )
                            }
                            .buttonStyle(.plain)

                            ForEach(recentNotes) { note in
                                let isSelected = selectedNoteIds.contains(note.id)
                                ZStack(alignment: .topLeading) {
                                    NoteThumbnailCard(
                                        note: note,
                                        subject: store.subjects.first(where: { $0.id == note.subjectId }),
                                        thumbnail: store.loadThumbnail(for: note.id),
                                        onOpen: {
                                            if isSelectionMode {
                                                toggleSelection(for: note.id)
                                            } else {
                                                onOpenNote(note.id)
                                            }
                                        },
                                        onToggleFavorite: {
                                            if isSelectionMode {
                                                toggleSelection(for: note.id)
                                            } else {
                                                store.toggleFavorite(noteId: note.id)
                                            }
                                        }
                                    )
                                    .opacity(isSelectionMode && !isSelected ? 0.8 : 1.0)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12)
                                            .strokeBorder(isSelected ? Color.blue : Color.clear, lineWidth: 3)
                                            .frame(height: 210),
                                        alignment: .top
                                    )
                                    .contextMenu {
                                        Button {
                                            store.toggleFavorite(noteId: note.id)
                                        } label: {
                                            Label(note.isFavorite ? "Bỏ yêu thích" : "Yêu thích", systemImage: "star")
                                        }
                                        Button(role: .destructive) {
                                            store.deleteNote(id: note.id)
                                        } label: {
                                            Label("Xóa tài liệu", systemImage: "trash")
                                        }
                                    }

                                    if isSelectionMode {
                                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                            .font(.title2)
                                            .foregroundStyle(isSelected ? .blue : .secondary)
                                            .background(Circle().fill(.white.opacity(0.9)))
                                            .padding(10)
                                            .onTapGesture { toggleSelection(for: note.id) }
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(24)
            }
            .background(Color(.systemGroupedBackground))
            .searchable(text: $searchText, prompt: "Tìm nhanh tài liệu hoặc file PDF...")
            .alert("Xóa \(selectedNoteIds.count) tài liệu đã chọn?", isPresented: $showBulkDeleteConfirm) {
                Button("Xóa vĩnh viễn", role: .destructive) {
                    for id in selectedNoteIds {
                        store.deleteNote(id: id)
                    }
                    selectedNoteIds.removeAll()
                    isSelectionMode = false
                }
                Button("Hủy", role: .cancel) {}
            } message: {
                Text("Các tài liệu và nét viết bên trong sẽ bị xóa khỏi iPad.")
            }
        }
    }

    private func toggleSelection(for id: UUID) {
        if selectedNoteIds.contains(id) {
            selectedNoteIds.remove(id)
        } else {
            selectedNoteIds.insert(id)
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
