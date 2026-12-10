import Foundation
import PDFKit
import PencilKit

@MainActor
final class NoteStore: ObservableObject {
    @Published var subjects: [Subject] = []
    @Published var notes: [NoteItem] = []

    private let fileManager = FileManager.default
    private let encoder: JSONEncoder = {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        return enc
    }()

    private let decoder: JSONDecoder = {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return dec
    }()

    var documentsDirectory: URL {
        fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    private var metadataURL: URL {
        documentsDirectory.appendingPathComponent("metadata.json")
    }

    private var notesRootDirectory: URL {
        documentsDirectory.appendingPathComponent("Notes", isDirectory: true)
    }

    init() {
        ensureDirectories()
        loadMetadata()
    }

    private func ensureDirectories() {
        try? fileManager.createDirectory(at: notesRootDirectory, withIntermediateDirectories: true)
    }

    func noteDirectory(for noteId: UUID) -> URL {
        notesRootDirectory.appendingPathComponent(noteId.uuidString, isDirectory: true)
    }

    func drawingURL(for noteId: UUID) -> URL {
        noteDirectory(for: noteId).appendingPathComponent("drawing.data")
    }

    func pdfURL(for noteId: UUID) -> URL {
        noteDirectory(for: noteId).appendingPathComponent("source.pdf")
    }

    func loadMetadata() {
        guard fileManager.fileExists(atPath: metadataURL.path),
              let data = try? Data(contentsOf: metadataURL),
              let metadata = try? decoder.decode(LibraryMetadata.self, from: data) else {
            seedDefaultData()
            return
        }
        self.subjects = metadata.subjects
        self.notes = metadata.notes.sorted { $0.updatedAt > $1.updatedAt }
    }

    func saveMetadata() {
        let metadata = LibraryMetadata(subjects: subjects, notes: notes)
        guard let data = try? encoder.encode(metadata) else { return }
        try? data.write(to: metadataURL, options: [.atomic])
    }

    private func seedDefaultData() {
        let study = Subject(name: "Học tập", colorHex: "#347EF1", icon: "graduationcap.fill")
        let work = Subject(name: "Công việc", colorHex: "#34C759", icon: "briefcase.fill")
        let personal = Subject(name: "Cá nhân", colorHex: "#FF9500", icon: "star.fill")
        self.subjects = [study, work, personal]

        let welcome = NoteItem(
            title: "Ghi chú đầu tiên",
            subjectId: study.id,
            template: .lined,
            pageCount: 1,
            hasPDF: false
        )
        self.notes = [welcome]
        try? fileManager.createDirectory(at: noteDirectory(for: welcome.id), withIntermediateDirectories: true)
        saveMetadata()
    }

    // MARK: - Subjects

    @discardableResult
    func createSubject(name: String, colorHex: String, icon: String) -> Subject {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let subject = Subject(
            name: trimmed.isEmpty ? "Môn học mới" : trimmed,
            colorHex: colorHex,
            icon: icon
        )
        subjects.append(subject)
        saveMetadata()
        return subject
    }

    func renameSubject(id: UUID, newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let index = subjects.firstIndex(where: { $0.id == id }) else { return }
        subjects[index].name = trimmed
        saveMetadata()
    }

    func deleteSubject(id: UUID) {
        subjects.removeAll { $0.id == id }
        for idx in notes.indices where notes[idx].subjectId == id {
            notes[idx].subjectId = nil
        }
        saveMetadata()
    }

    // MARK: - Notes

    @discardableResult
    func createNote(title: String? = nil, subjectId: UUID?, template: PaperTemplate = .lined) -> NoteItem {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd/MM HH:mm"
        let defaultTitle = "Ghi chú \(formatter.string(from: Date()))"
        let finalTitle = (title?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? defaultTitle

        let note = NoteItem(
            title: finalTitle,
            subjectId: subjectId,
            template: template,
            pageCount: 1,
            hasPDF: false
        )
        try? fileManager.createDirectory(at: noteDirectory(for: note.id), withIntermediateDirectories: true)
        notes.insert(note, at: 0)
        saveMetadata()
        return note
    }

    func importPDF(from sourceURL: URL, subjectId: UUID?) throws -> NoteItem {
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if accessed {
                sourceURL.stopAccessingSecurityScopedResource()
            }
        }

        let noteId = UUID()
        let dir = noteDirectory(for: noteId)
        try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)

        let destination = pdfURL(for: noteId)
        if fileManager.fileExists(atPath: destination.path) {
            try fileManager.removeItem(at: destination)
        }
        try fileManager.copyItem(at: sourceURL, to: destination)

        let pdfDoc = PDFDocument(url: destination)
        let pageCount = max(1, pdfDoc?.pageCount ?? 1)
        let title = sourceURL.deletingPathExtension().lastPathComponent

        let note = NoteItem(
            id: noteId,
            title: title.isEmpty ? "Tài liệu PDF" : title,
            subjectId: subjectId,
            template: .blank,
            pageCount: pageCount,
            hasPDF: true
        )
        notes.insert(note, at: 0)
        saveMetadata()
        return note
    }

    func updateNote(_ updated: NoteItem) {
        guard let index = notes.firstIndex(where: { $0.id == updated.id }) else { return }
        var copy = updated
        copy.updatedAt = Date()
        notes[index] = copy
        notes.sort { $0.updatedAt > $1.updatedAt }
        saveMetadata()
    }

    func deleteNote(id: UUID) {
        notes.removeAll { $0.id == id }
        try? fileManager.removeItem(at: noteDirectory(for: id))
        saveMetadata()
    }

    func filteredNotes(for selection: SidebarSelection, searchText: String) -> [NoteItem] {
        let byFolder: [NoteItem]
        switch selection {
        case .allNotes:
            byFolder = notes
        case .unfiled:
            byFolder = notes.filter { $0.subjectId == nil }
        case .subject(let id):
            byFolder = notes.filter { $0.subjectId == id }
        }

        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return byFolder }
        return byFolder.filter { $0.title.localizedCaseInsensitiveContains(query) }
    }

    // MARK: - PencilKit Drawing Persistence

    func loadDrawing(for noteId: UUID) -> PKDrawing {
        let url = drawingURL(for: noteId)
        guard let data = try? Data(contentsOf: url),
              let drawing = try? PKDrawing(data: data) else {
            return PKDrawing()
        }
        return drawing
    }

    func saveDrawing(_ drawing: PKDrawing, for noteId: UUID) {
        let dir = noteDirectory(for: noteId)
        try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        let data = drawing.dataRepresentation()
        try? data.write(to: drawingURL(for: noteId), options: [.atomic])

        if let index = notes.firstIndex(where: { $0.id == noteId }) {
            notes[index].updatedAt = Date()
            saveMetadata()
        }
    }
}
