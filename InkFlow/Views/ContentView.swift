import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject private var store: NoteStore

    @State private var sidebarSelection: SidebarSelection? = .allNotes
    @State private var selectedNoteId: UUID?
    @State private var searchText: String = ""
    @State private var showNewSubjectSheet: Bool = false
    @State private var showPDFImporter: Bool = false
    @State private var importErrorMessage: String?
    @State private var subjectToRename: Subject?
    @State private var draftSubjectName: String = ""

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
        case .unfiled:
            return "Chưa phân loại"
        case .subject(let id):
            return store.subjects.first(where: { $0.id == id })?.name ?? "Thư mục"
        }
    }

    var body: some View {
        NavigationSplitView {
            sidebarView
        } content: {
            notesListView
        } detail: {
            if let selectedNoteId {
                NoteEditorView(noteId: selectedNoteId)
            } else {
                ContentUnavailablePlaceholder(
                    title: "Chào mừng đến với InkFlow",
                    subtitle: "Chọn một ghi chú hoặc bấm nút tạo mới ở góc trên để viết bằng Apple Pencil."
                )
            }
        }
        .onAppear {
            if selectedNoteId == nil {
                selectedNoteId = store.notes.first?.id
            }
        }
        .sheet(isPresented: $showNewSubjectSheet) {
            NewSubjectSheet { name, colorHex, icon in
                let created = store.createSubject(name: name, colorHex: colorHex, icon: icon)
                sidebarSelection = .subject(created.id)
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
                    selectedNoteId = imported.id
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
        .alert("Đổi tên thư mục", isPresented: Binding(
            get: { subjectToRename != nil },
            set: { if !$0 { subjectToRename = nil } }
        )) {
            TextField("Tên thư mục", text: $draftSubjectName)
            Button("Hủy", role: .cancel) { subjectToRename = nil }
            Button("Lưu") {
                if let subject = subjectToRename {
                    store.renameSubject(id: subject.id, newName: draftSubjectName)
                }
                subjectToRename = nil
            }
        }
    }

    // MARK: - Sidebar

    private var sidebarView: some View {
        List(selection: $sidebarSelection) {
            Section("Thư viện") {
                NavigationLink(value: SidebarSelection.allNotes) {
                    Label {
                        HStack {
                            Text("Tất cả ghi chú")
                            Spacer()
                            Text("\(store.notes.count)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "tray.full.fill")
                            .foregroundStyle(Color.accentColor)
                    }
                }

                NavigationLink(value: SidebarSelection.unfiled) {
                    Label {
                        HStack {
                            Text("Chưa phân loại")
                            Spacer()
                            Text("\(store.notes.filter { $0.subjectId == nil }.count)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "tray")
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Section("Môn học / Thư mục") {
                ForEach(store.subjects) { subject in
                    NavigationLink(value: SidebarSelection.subject(subject.id)) {
                        Label {
                            HStack {
                                Text(subject.name)
                                Spacer()
                                Text("\(store.notes.filter { $0.subjectId == subject.id }.count)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: subject.icon)
                                .foregroundStyle(subject.color)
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
                            Label("Xóa thư mục", systemImage: "trash")
                        }
                    }
                }
            }
        }
        .navigationTitle("InkFlow")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    showNewSubjectSheet = true
                } label: {
                    Image(systemName: "folder.badge.plus")
                }
                .help("Thêm thư mục mới")
            }
        }
    }

    // MARK: - Notes List

    private var notesListView: some View {
        List(selection: $selectedNoteId) {
            if displayedNotes.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "note.text")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text("Chưa có ghi chú nào")
                        .font(.headline)
                    Text("Bấm nút + để tạo sổ ghi chú hoặc nhập file PDF.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
                .listRowBackground(Color.clear)
            } else {
                ForEach(displayedNotes) { note in
                    NoteRowView(
                        note: note,
                        subject: store.subjects.first(where: { $0.id == note.subjectId })
                    )
                    .tag(note.id)
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            if selectedNoteId == note.id {
                                selectedNoteId = nil
                            }
                            store.deleteNote(id: note.id)
                        } label: {
                            Label("Xóa", systemImage: "trash")
                        }
                    }
                }
            }
        }
        .searchable(text: $searchText, prompt: "Tìm ghi chú...")
        .navigationTitle(listTitle)
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                Button {
                    showPDFImporter = true
                } label: {
                    Image(systemName: "doc.badge.arrow.up")
                }
                .help("Nhập file PDF")

                Menu {
                    ForEach(PaperTemplate.allCases) { tpl in
                        Button {
                            let created = store.createNote(
                                subjectId: currentSubjectIdForCreation,
                                template: tpl
                            )
                            selectedNoteId = created.id
                        } label: {
                            Label("Tạo sổ \(tpl.displayName)", systemImage: tpl.systemImage)
                        }
                    }
                } label: {
                    Image(systemName: "square.and.pencil")
                } primaryAction: {
                    let created = store.createNote(
                        subjectId: currentSubjectIdForCreation,
                        template: .lined
                    )
                    selectedNoteId = created.id
                }
                .help("Tạo ghi chú mới")
            }
        }
    }
}

private struct NoteRowView: View {
    let note: NoteItem
    let subject: Subject?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: note.hasPDF ? "doc.richtext.fill" : note.template.systemImage)
                    .foregroundStyle(note.hasPDF ? .red : .accentColor)
                    .font(.subheadline)
                Text(note.title)
                    .font(.headline)
                    .lineLimit(1)
            }

            HStack(spacing: 8) {
                Text(note.updatedAt, style: .date)
                Text("•")
                Text("\(note.pageCount) trang")
                if let subject {
                    Text("•")
                    Text(subject.name)
                        .foregroundStyle(subject.color)
                        .lineLimit(1)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}
