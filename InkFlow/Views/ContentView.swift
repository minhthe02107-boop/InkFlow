import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject private var store: NoteStore

    @State private var sidebarSelection: SidebarSelection? = .allNotes
    @State private var openedNoteId: UUID?
    @State private var searchText: String = ""
    @State private var isGridView: Bool = true
    @State private var showNewSubjectSheet: Bool = false
    @State private var showNewDividerAlert: Bool = false
    @State private var draftDividerName: String = ""
    @State private var showPDFImporter: Bool = false
    @State private var importErrorMessage: String?
    @State private var subjectToRename: Subject?
    @State private var draftSubjectName: String = ""
    @State private var noteToRename: NoteItem?
    @State private var draftNoteTitle: String = ""
    @State private var expandedDividers: Set<UUID> = []

    private var currentSelection: SidebarSelection {
        sidebarSelection ?? .allNotes
    }

    private var currentSubjectIdForCreation: UUID? {
        if case .subject(let id) = currentSelection {
            return id
        }
        return nil
    }

    private var displayedNotes: [NoteItem] {
        store.filteredNotes(for: currentSelection, searchText: searchText)
    }

    private var listTitle: String {
        switch currentSelection {
        case .allNotes:
            return "Tất cả ghi chú"
        case .recent:
            return "Gần đây"
        case .favorites:
            return "Yêu thích"
        case .unfiled:
            return "Chưa phân loại"
        case .subject(let id):
            return store.subjects.first(where: { $0.id == id })?.name ?? "Môn học"
        }
    }

    var body: some View {
        Group {
            if let noteId = openedNoteId {
                NoteEditorView(noteId: noteId) {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        openedNoteId = nil
                    }
                }
                .transition(.opacity)
            } else {
                NavigationSplitView {
                    sidebarView
                } detail: {
                    libraryDetailView
                }
            }
        }
        .onAppear {
            if expandedDividers.isEmpty {
                expandedDividers = Set(store.dividers.map { $0.id })
            }
        }
        .sheet(isPresented: $showNewSubjectSheet) {
            NewSubjectSheet(dividers: store.dividers) { name, dividerId, colorHex, icon in
                let created = store.createSubject(name: name, dividerId: dividerId, colorHex: colorHex, icon: icon)
                if let dividerId {
                    expandedDividers.insert(dividerId)
                }
                sidebarSelection = .subject(created.id)
            }
        }
        .alert("Tạo nhóm mới (Divider)", isPresented: $showNewDividerAlert) {
            TextField("Ví dụ: Học kỳ 1, Dự án 2026...", text: $draftDividerName)
            Button("Hủy", role: .cancel) { draftDividerName = "" }
            Button("Tạo") {
                let div = store.createDivider(name: draftDividerName)
                expandedDividers.insert(div.id)
                draftDividerName = ""
            }
        }
        .fileImporter(
            isPresented: $showPDFImporter,
            allowedContentTypes: [.pdf],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                do {
                    let imported = try store.importPDF(from: url, subjectId: currentSubjectIdForCreation)
                    openedNoteId = imported.id
                } catch {
                    importErrorMessage = error.localizedDescription
                }
            case .failure(let error):
                importErrorMessage = error.localizedDescription
            }
        }
        .alert("Lỗi nhập PDF", isPresented: Binding(
            get: { importErrorMessage != nil },
            set: { if !$0 { importErrorMessage = nil } }
        )) {
            Button("Đóng", role: .cancel) {}
        } message: {
            Text(importErrorMessage ?? "")
        }
        .alert("Đổi tên môn học", isPresented: Binding(
            get: { subjectToRename != nil },
            set: { if !$0 { subjectToRename = nil } }
        )) {
            TextField("Tên môn học", text: $draftSubjectName)
            Button("Hủy", role: .cancel) { subjectToRename = nil }
            Button("Lưu") {
                if let subject = subjectToRename {
                    store.renameSubject(id: subject.id, newName: draftSubjectName)
                }
                subjectToRename = nil
            }
        }
        .alert("Đổi tên ghi chú", isPresented: Binding(
            get: { noteToRename != nil },
            set: { if !$0 { noteToRename = nil } }
        )) {
            TextField("Tên ghi chú", text: $draftNoteTitle)
            Button("Hủy", role: .cancel) { noteToRename = nil }
            Button("Lưu") {
                if var note = noteToRename {
                    let trimmed = draftNoteTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        note.title = trimmed
                        store.updateNote(note)
                    }
                }
                noteToRename = nil
            }
        }
    }

    // MARK: - Notability-style Left Sidebar

    private var sidebarView: some View {
        List(selection: $sidebarSelection) {
            Section {
                sidebarRow(
                    title: "Tất cả ghi chú",
                    icon: "doc.on.doc.fill",
                    color: .blue,
                    count: store.notes.count,
                    value: .allNotes
                )
                sidebarRow(
                    title: "Gần đây",
                    icon: "clock.fill",
                    color: .teal,
                    count: min(20, store.notes.count),
                    value: .recent
                )
                sidebarRow(
                    title: "Yêu thích",
                    icon: "star.fill",
                    color: .orange,
                    count: store.notes.filter { $0.isFavorite }.count,
                    value: .favorites
                )
                sidebarRow(
                    title: "Chưa phân loại",
                    icon: "tray.fill",
                    color: .gray,
                    count: store.notes.filter { $0.subjectId == nil }.count,
                    value: .unfiled
                )
            }

            // Dividers with nested Subjects
            ForEach(store.dividers) { divider in
                let childSubjects = store.subjects.filter { $0.dividerId == divider.id }
                Section {
                    DisclosureGroup(
                        isExpanded: Binding(
                            get: { expandedDividers.contains(divider.id) },
                            set: { isOpen in
                                if isOpen { expandedDividers.insert(divider.id) }
                                else { expandedDividers.remove(divider.id) }
                            }
                        )
                    ) {
                        ForEach(childSubjects) { subject in
                            subjectRow(subject)
                        }
                    } label: {
                        HStack {
                            Text(divider.name)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.primary)
                            Spacer()
                            Text("\(childSubjects.count)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .contextMenu {
                            Button(role: .destructive) {
                                store.deleteDivider(id: divider.id)
                            } label: {
                                Label("Xóa nhóm", systemImage: "trash")
                            }
                        }
                    }
                }
            }

            // Standalone subjects not in any divider
            let ungroupedSubjects = store.subjects.filter { $0.dividerId == nil }
            if !ungroupedSubjects.isEmpty {
                Section("Môn học khác") {
                    ForEach(ungroupedSubjects) { subject in
                        subjectRow(subject)
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .navigationTitle("InkFlow")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button {
                        showNewSubjectSheet = true
                    } label: {
                        Label("Thêm môn học (Subject)", systemImage: "folder.badge.plus")
                    }

                    Button {
                        draftDividerName = ""
                        showNewDividerAlert = true
                    } label: {
                        Label("Thêm nhóm (Divider)", systemImage: "rectangle.stack.badge.plus")
                    }
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                }
            }
        }
    }

    private func sidebarRow(
        title: String,
        icon: String,
        color: Color,
        count: Int,
        value: SidebarSelection
    ) -> some View {
        NavigationLink(value: value) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .foregroundStyle(color)
                    .frame(width: 22)
                Text(title)
                    .font(.body)
                Spacer()
                Text("\(count)")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func subjectRow(_ subject: Subject) -> some View {
        NavigationLink(value: SidebarSelection.subject(subject.id)) {
            HStack(spacing: 10) {
                Circle()
                    .fill(subject.color)
                    .frame(width: 10, height: 10)
                Image(systemName: subject.icon)
                    .foregroundStyle(subject.color)
                    .font(.subheadline)
                Text(subject.name)
                    .lineLimit(1)
                Spacer()
                Text("\(store.notes.filter { $0.subjectId == subject.id }.count)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .contextMenu {
            Button {
                draftSubjectName = subject.name
                subjectToRename = subject
            } label: {
                Label("Đổi tên", systemImage: "pencil")
            }

            Button(role: .destructive) {
                if sidebarSelection == .subject(subject.id) {
                    sidebarSelection = .allNotes
                }
                store.deleteSubject(id: subject.id)
            } label: {
                Label("Xóa môn học", systemImage: "trash")
            }
        }
    }

    // MARK: - Right Library Area (Card Grid or List)

    private var libraryDetailView: some View {
        Group {
            if displayedNotes.isEmpty {
                VStack(spacing: 14) {
                    Image(systemName: "note.text.badge.plus")
                        .font(.system(size: 56))
                        .foregroundStyle(.blue.opacity(0.75))
                    Text("Chưa có ghi chú nào")
                        .font(.title2.weight(.semibold))
                    Text("Bấm nút Tạo mới ở góc trên phải hoặc nhập file PDF để bắt đầu viết bằng Apple Pencil.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 340)

                    HStack(spacing: 12) {
                        Button {
                            let created = store.createNote(subjectId: currentSubjectIdForCreation, template: .lined)
                            openedNoteId = created.id
                        } label: {
                            Label("Tạo ghi chú mới", systemImage: "square.and.pencil")
                        }
                        .buttonStyle(.borderedProminent)

                        Button {
                            showPDFImporter = true
                        } label: {
                            Label("Nhập PDF", systemImage: "doc.badge.arrow.up")
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(.top, 4)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(.systemGroupedBackground))
            } else if isGridView {
                ScrollView {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 185, maximum: 235), spacing: 20)],
                        spacing: 22
                    ) {
                        ForEach(displayedNotes) { note in
                            NoteThumbnailCard(
                                note: note,
                                subject: store.subjects.first(where: { $0.id == note.subjectId }),
                                thumbnail: store.loadThumbnail(for: note.id),
                                onOpen: {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        openedNoteId = note.id
                                    }
                                },
                                onToggleFavorite: {
                                    store.toggleFavorite(noteId: note.id)
                                }
                            )
                            .contextMenu { noteContextMenu(for: note) }
                        }
                    }
                    .padding(20)
                }
                .background(Color(.systemGroupedBackground))
            } else {
                List {
                    ForEach(displayedNotes) { note in
                        Button {
                            openedNoteId = note.id
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: note.hasPDF ? "doc.richtext.fill" : note.template.systemImage)
                                    .foregroundStyle(note.hasPDF ? .red : .blue)
                                    .font(.title3)
                                    .frame(width: 28)

                                VStack(alignment: .leading, spacing: 4) {
                                    Text(note.title)
                                        .font(.headline)
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    HStack(spacing: 8) {
                                        Text(note.updatedAt, style: .date)
                                        Text("•")
                                        Text("\(note.pageCount) trang")
                                        if note.hasAudio {
                                            Image(systemName: "waveform")
                                                .foregroundStyle(.blue)
                                        }
                                        if let subject = store.subjects.first(where: { $0.id == note.subjectId }) {
                                            Text("•")
                                            Text(subject.name)
                                                .foregroundStyle(subject.color)
                                        }
                                    }
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                }

                                Spacer()

                                if note.isFavorite {
                                    Image(systemName: "star.fill")
                                        .foregroundStyle(.orange)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        .contextMenu { noteContextMenu(for: note) }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                store.deleteNote(id: note.id)
                            } label: {
                                Label("Xóa", systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
        .searchable(text: $searchText, prompt: "Tìm kiếm ghi chú...")
        .navigationTitle(listTitle)
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                Button {
                    withAnimation { isGridView.toggle() }
                } label: {
                    Image(systemName: isGridView ? "list.bullet" : "square.grid.2x2")
                }
                .help(isGridView ? "Xem dạng danh sách" : "Xem dạng lưới thẻ")

                Button {
                    showPDFImporter = true
                } label: {
                    Image(systemName: "doc.badge.arrow.up")
                }
                .help("Nhập file PDF")

                Menu {
                    Section("Giấy sáng") {
                        ForEach(PaperTemplate.allCases) { tpl in
                            Button {
                                let created = store.createNote(
                                    subjectId: currentSubjectIdForCreation,
                                    template: tpl,
                                    paperColor: .white
                                )
                                openedNoteId = created.id
                            } label: {
                                Label("Giấy trắng — \(tpl.displayName)", systemImage: tpl.systemImage)
                            }
                        }
                    }
                    Section("Giấy dịu mắt / Nền tối") {
                        Button {
                            let created = store.createNote(
                                subjectId: currentSubjectIdForCreation,
                                template: .lined,
                                paperColor: .cream
                            )
                            openedNoteId = created.id
                        } label: {
                            Label("Giấy kem kẻ ngang", systemImage: "sun.haze")
                        }
                        Button {
                            let created = store.createNote(
                                subjectId: currentSubjectIdForCreation,
                                template: .dotted,
                                paperColor: .dark
                            )
                            openedNoteId = created.id
                        } label: {
                            Label("Giấy tối (Dark Mode)", systemImage: "moon.fill")
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "square.and.pencil")
                        Text("Mới")
                            .fontWeight(.semibold)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.blue)
                    .foregroundStyle(.white)
                    .clipShape(Capsule())
                } primaryAction: {
                    let created = store.createNote(
                        subjectId: currentSubjectIdForCreation,
                        template: .lined,
                        paperColor: .white
                    )
                    openedNoteId = created.id
                }
            }
        }
    }

    @ViewBuilder
    private func noteContextMenu(for note: NoteItem) -> some View {
        Button {
            store.toggleFavorite(noteId: note.id)
        } label: {
            Label(note.isFavorite ? "Bỏ yêu thích" : "Đánh dấu yêu thích", systemImage: note.isFavorite ? "star.slash" : "star.fill")
        }

        Button {
            draftNoteTitle = note.title
            noteToRename = note
        } label: {
            Label("Đổi tên", systemImage: "pencil")
        }

        Menu {
            Button {
                var updated = note
                updated.subjectId = nil
                store.updateNote(updated)
            } label: {
                Label("Chưa phân loại", systemImage: "tray")
            }
            ForEach(store.subjects) { subject in
                Button {
                    var updated = note
                    updated.subjectId = subject.id
                    store.updateNote(updated)
                } label: {
                    Label(subject.name, systemImage: subject.icon)
                }
            }
        } label: {
            Label("Chuyển môn học", systemImage: "folder")
        }

        Divider()

        Button(role: .destructive) {
            store.deleteNote(id: note.id)
        } label: {
            Label("Xóa ghi chú", systemImage: "trash")
        }
    }
}

private struct NoteThumbnailCard: View {
    let note: NoteItem
    let subject: Subject?
    let thumbnail: UIImage?
    let onOpen: () -> Void
    let onToggleFavorite: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Thumbnail Preview Area
            ZStack(alignment: .topTrailing) {
                Group {
                    if let thumbnail {
                        Image(uiImage: thumbnail)
                            .resizable()
                            .scaledToFill()
                    } else {
                        miniPaperPreview
                    }
                }
                .frame(height: 210)
                .frame(maxWidth: .infinity)
                .clipped()
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(Color.black.opacity(0.08), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.07), radius: 5, x: 0, y: 2)

                // Badges
                VStack(alignment: .trailing, spacing: 6) {
                    Button(action: onToggleFavorite) {
                        Image(systemName: note.isFavorite ? "star.fill" : "star")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(note.isFavorite ? .orange : .secondary)
                            .padding(6)
                            .background(.ultraThinMaterial)
                            .clipShape(Circle())
                    }

                    if note.hasPDF {
                        Text("PDF")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Color.red.opacity(0.9))
                            .clipShape(Capsule())
                    }

                    if note.hasAudio {
                        Image(systemName: "waveform")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(5)
                            .background(Color.blue.opacity(0.9))
                            .clipShape(Circle())
                    }
                }
                .padding(8)
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onOpen)

            // Title & Meta
            VStack(alignment: .leading, spacing: 3) {
                Text(note.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                HStack(spacing: 5) {
                    Text(note.updatedAt, style: .date)
                    Text("•")
                    Text("\(note.pageCount) tr.")
                    if let subject {
                        Spacer()
                        Circle()
                            .fill(subject.color)
                            .frame(width: 7, height: 7)
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 2)
            .onTapGesture(perform: onOpen)
        }
    }

    private var miniPaperPreview: some View {
        ZStack {
            note.paperColor.swiftUIColor
            VStack(spacing: 14) {
                if note.template == .lined || note.template == .grid {
                    ForEach(0..<10, id: \.self) { _ in
                        Rectangle()
                            .fill(Color(note.paperColor.lineUIColor))
                            .frame(height: 0.7)
                    }
                } else if note.template == .dotted {
                    Image(systemName: "circle.grid.3x3.fill")
                        .font(.largeTitle)
                        .foregroundStyle(Color(note.paperColor.lineUIColor).opacity(0.7))
                }
            }
            .padding(.horizontal, 14)
        }
    }
}
