import Foundation
import PDFKit
import PencilKit
import UIKit

@MainActor
final class NoteStore: ObservableObject {
    @Published var dividers: [DividerGroup] = []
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

    func pageDrawingsDirectory(for noteId: UUID) -> URL {
        noteDirectory(for: noteId).appendingPathComponent("pages", isDirectory: true)
    }

    func pageDrawingURL(for noteId: UUID, pageIndex: Int) -> URL {
        pageDrawingsDirectory(for: noteId).appendingPathComponent("page_\(pageIndex).data")
    }

    func pdfURL(for noteId: UUID) -> URL {
        noteDirectory(for: noteId).appendingPathComponent("source.pdf")
    }

    func audioURL(for noteId: UUID) -> URL {
        noteDirectory(for: noteId).appendingPathComponent("audio.m4a")
    }

    func overlaysURL(for noteId: UUID) -> URL {
        noteDirectory(for: noteId).appendingPathComponent("elements.json")
    }

    func thumbnailURL(for noteId: UUID) -> URL {
        noteDirectory(for: noteId).appendingPathComponent("thumbnail.png")
    }

    func imagesDirectory(for noteId: UUID) -> URL {
        noteDirectory(for: noteId).appendingPathComponent("images", isDirectory: true)
    }

    func loadMetadata() {
        guard fileManager.fileExists(atPath: metadataURL.path),
              let data = try? Data(contentsOf: metadataURL),
              let metadata = try? decoder.decode(LibraryMetadata.self, from: data) else {
            seedDefaultData()
            return
        }
        self.dividers = metadata.dividers
        self.subjects = metadata.subjects
        self.notes = metadata.notes.sorted { $0.updatedAt > $1.updatedAt }
    }

    func saveMetadata() {
        let metadata = LibraryMetadata(dividers: dividers, subjects: subjects, notes: notes)
        guard let data = try? encoder.encode(metadata) else { return }
        try? data.write(to: metadataURL, options: [.atomic])
    }

    private func seedDefaultData() {
        let schoolDivider = DividerGroup(name: "Học tập")
        let workDivider = DividerGroup(name: "Công việc & Cá nhân")
        self.dividers = [schoolDivider, workDivider]

        let math = Subject(name: "Toán & Khoa học", dividerId: schoolDivider.id, colorHex: "#347EF1", icon: "graduationcap.fill")
        let english = Subject(name: "Ngoại ngữ", dividerId: schoolDivider.id, colorHex: "#AF52DE", icon: "book.fill")
        let work = Subject(name: "Ghi chú công việc", dividerId: workDivider.id, colorHex: "#34C759", icon: "briefcase.fill")
        let personal = Subject(name: "Ý tưởng cá nhân", dividerId: workDivider.id, colorHex: "#FF9500", icon: "lightbulb.fill")
        self.subjects = [math, english, work, personal]

        let welcome = NoteItem(
            title: "Chào mừng đến InkFlow 2.0",
            subjectId: math.id,
            template: .lined,
            paperColor: .white,
            pageCount: 1,
            hasPDF: false,
            isFavorite: true
        )
        self.notes = [welcome]
        try? fileManager.createDirectory(at: noteDirectory(for: welcome.id), withIntermediateDirectories: true)
        saveMetadata()
    }

    // MARK: - Dividers

    @discardableResult
    func createDivider(name: String) -> DividerGroup {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let divider = DividerGroup(name: trimmed.isEmpty ? "Nhóm mới" : trimmed)
        dividers.append(divider)
        saveMetadata()
        return divider
    }

    func deleteDivider(id: UUID) {
        dividers.removeAll { $0.id == id }
        for idx in subjects.indices where subjects[idx].dividerId == id {
            subjects[idx].dividerId = nil
        }
        saveMetadata()
    }

    // MARK: - Subjects

    @discardableResult
    func createSubject(name: String, dividerId: UUID?, colorHex: String, icon: String) -> Subject {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let subject = Subject(
            name: trimmed.isEmpty ? "Môn học mới" : trimmed,
            dividerId: dividerId,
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
    func createNote(
        title: String? = nil,
        subjectId: UUID?,
        template: PaperTemplate = .lined,
        paperColor: PaperColor = .white
    ) -> NoteItem {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd/MM HH:mm"
        let defaultTitle = "Ghi chú \(formatter.string(from: Date()))"
        let finalTitle = (title?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? defaultTitle

        let note = NoteItem(
            title: finalTitle,
            subjectId: subjectId,
            template: template,
            paperColor: paperColor,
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
            paperColor: .white,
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

    func toggleFavorite(noteId: UUID) {
        guard let index = notes.firstIndex(where: { $0.id == noteId }) else { return }
        notes[index].isFavorite.toggle()
        saveMetadata()
    }

    func setHasAudio(_ hasAudio: Bool, for noteId: UUID) {
        guard let index = notes.firstIndex(where: { $0.id == noteId }) else { return }
        notes[index].hasAudio = hasAudio
        notes[index].updatedAt = Date()
        saveMetadata()
    }

    func deleteAudio(for noteId: UUID) {
        try? fileManager.removeItem(at: audioURL(for: noteId))
        setHasAudio(false, for: noteId)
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
        case .recent:
            byFolder = Array(notes.sorted { $0.updatedAt > $1.updatedAt }.prefix(20))
        case .favorites:
            byFolder = notes.filter { $0.isFavorite }
        case .unfiled:
            byFolder = notes.filter { $0.subjectId == nil }
        case .subject(let id):
            byFolder = notes.filter { $0.subjectId == id }
        }

        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return byFolder }
        return byFolder.filter { $0.title.localizedCaseInsensitiveContains(query) }
    }

    // MARK: - Per-Page PencilKit Drawing Persistence

    func loadPageDrawings(for noteId: UUID, pageFrames: [CGRect]) -> [Int: PKDrawing] {
        var result: [Int: PKDrawing] = [:]
        let pagesDir = pageDrawingsDirectory(for: noteId)

        if fileManager.fileExists(atPath: pagesDir.path) {
            for index in 0..<pageFrames.count {
                let url = pageDrawingURL(for: noteId, pageIndex: index)
                if let data = try? Data(contentsOf: url),
                   let drawing = try? PKDrawing(data: data),
                   !drawing.strokes.isEmpty {
                    result[index] = drawing
                }
            }
        }

        // Migrate legacy single-canvas drawing.data into per-page drawings if needed
        let legacyURL = drawingURL(for: noteId)
        if result.isEmpty,
           fileManager.fileExists(atPath: legacyURL.path),
           let data = try? Data(contentsOf: legacyURL),
           let legacyDrawing = try? PKDrawing(data: data),
           !legacyDrawing.strokes.isEmpty {
            var buckets: [Int: [PKStroke]] = [:]
            for stroke in legacyDrawing.strokes {
                let bounds = stroke.renderBounds
                let centerY = bounds.midY
                if let pageIndex = pageFrames.firstIndex(where: { centerY >= $0.minY - 12 && centerY <= $0.maxY + 12 }) {
                    let pageOrigin = pageFrames[pageIndex].origin
                    let transform = CGAffineTransform(translationX: -pageOrigin.x, y: -pageOrigin.y)
                    var shifted = stroke
                    shifted.transform = stroke.transform.concatenating(transform)
                    buckets[pageIndex, default: []].append(shifted)
                }
            }
            for (pageIndex, strokes) in buckets {
                let pageDrawing = PKDrawing(strokes: strokes)
                result[pageIndex] = pageDrawing
                savePageDrawing(pageDrawing, pageIndex: pageIndex, for: noteId, updateTimestamp: false)
            }
        }

        return result
    }

    func savePageDrawing(
        _ drawing: PKDrawing,
        pageIndex: Int,
        for noteId: UUID,
        updateTimestamp: Bool = true
    ) {
        let dir = pageDrawingsDirectory(for: noteId)
        try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = pageDrawingURL(for: noteId, pageIndex: pageIndex)
        if drawing.strokes.isEmpty {
            try? fileManager.removeItem(at: url)
        } else {
            let data = drawing.dataRepresentation()
            try? data.write(to: url, options: [.atomic])
        }

        if updateTimestamp, let index = notes.firstIndex(where: { $0.id == noteId }) {
            notes[index].updatedAt = Date()
            if pageIndex == 0 {
                saveThumbnail(for: notes[index], firstPageDrawing: drawing)
            }
            saveMetadata()
        }
    }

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
            saveThumbnail(for: notes[index], firstPageDrawing: drawing)
            saveMetadata()
        }
    }

    func loadOverlays(for noteId: UUID) -> NoteOverlayData {
        let url = overlaysURL(for: noteId)
        guard let data = try? Data(contentsOf: url),
              let overlays = try? decoder.decode(NoteOverlayData.self, from: data) else {
            return NoteOverlayData()
        }
        return overlays
    }

    func saveOverlays(_ overlays: NoteOverlayData, for noteId: UUID) {
        let dir = noteDirectory(for: noteId)
        try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        if let data = try? encoder.encode(overlays) {
            try? data.write(to: overlaysURL(for: noteId), options: [.atomic])
        }
        if let index = notes.firstIndex(where: { $0.id == noteId }) {
            notes[index].updatedAt = Date()
            saveMetadata()
        }
    }

    func saveInsertedImage(_ image: UIImage, for noteId: UUID, at point: CGPoint) -> NoteImageItem? {
        let imgDir = imagesDirectory(for: noteId)
        try? fileManager.createDirectory(at: imgDir, withIntermediateDirectories: true)
        let filename = "\(UUID().uuidString).jpg"
        let url = imgDir.appendingPathComponent(filename)
        guard let data = image.jpegData(compressionQuality: 0.85) else { return nil }
        do {
            try data.write(to: url, options: [.atomic])
            let aspect = image.size.height > 0 ? (image.size.width / image.size.height) : 1.0
            let targetWidth: Double = 280
            let targetHeight: Double = max(80, min(420, targetWidth / max(0.25, Double(aspect))))
            return NoteImageItem(
                filename: filename,
                x: Double(point.x),
                y: Double(point.y),
                width: targetWidth,
                height: targetHeight
            )
        } catch {
            return nil
        }
    }

    func loadInsertedImage(filename: String, for noteId: UUID) -> UIImage? {
        let url = imagesDirectory(for: noteId).appendingPathComponent(filename)
        return UIImage(contentsOfFile: url.path)
    }

    func loadThumbnail(for noteId: UUID) -> UIImage? {
        UIImage(contentsOfFile: thumbnailURL(for: noteId).path)
    }

    private func saveThumbnail(for note: NoteItem, firstPageDrawing: PKDrawing) {
        let localPageRect = CGRect(
            x: 0,
            y: 0,
            width: PageLayoutMetrics.pageWidth,
            height: PageLayoutMetrics.defaultPageHeight
        )
        let thumbSize = CGSize(width: 240, height: 320)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.5
        format.opaque = true

        let pdfDoc = note.hasPDF ? PDFDocument(url: pdfURL(for: note.id)) : nil
        let renderer = UIGraphicsImageRenderer(size: thumbSize, format: format)
        let image = renderer.image { ctx in
            let rect = CGRect(origin: .zero, size: thumbSize)
            if let pdfPage = pdfDoc?.page(at: 0) {
                PageLayoutMetrics.drawPDFPage(pdfPage, in: rect, context: ctx.cgContext)
            } else {
                PageLayoutMetrics.drawPaperPattern(
                    note.template,
                    paperColor: note.paperColor,
                    in: rect,
                    context: ctx.cgContext
                )
            }
            let inkImg = firstPageDrawing.image(from: localPageRect, scale: 0.5)
            inkImg.draw(in: rect)
        }
        if let pngData = image.pngData() {
            try? pngData.write(to: thumbnailURL(for: note.id), options: [.atomic])
        }
    }
}
