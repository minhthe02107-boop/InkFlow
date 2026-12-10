import PencilKit
import SwiftUI

struct CapturedAIImage: Identifiable {
    let id = UUID()
    let image: UIImage
}

struct NoteEditorView: View {
    @EnvironmentObject private var store: NoteStore
    let noteId: UUID

    @StateObject private var canvasController = NoteCanvasController()
    @State private var pencilOnly: Bool = true
    @State private var isSnipMode: Bool = false
    @State private var capturedAIImage: CapturedAIImage?
    @State private var showRenameAlert: Bool = false
    @State private var draftTitle: String = ""
    @State private var showClearConfirm: Bool = false
    @State private var exportedPDFURL: URL?
    @State private var showShareSheet: Bool = false
    @State private var exportErrorMessage: String?

    private var note: NoteItem? {
        store.notes.first(where: { $0.id == noteId })
    }

    var body: some View {
        Group {
            if let note {
                NoteCanvasRepresentable(
                    noteId: note.id,
                    template: note.template,
                    pageCount: note.pageCount,
                    pdfURL: note.hasPDF ? store.pdfURL(for: note.id) : nil,
                    pencilOnly: pencilOnly,
                    isSnipMode: isSnipMode,
                    loadDrawing: { store.loadDrawing(for: note.id) },
                    controller: canvasController,
                    onDrawingChanged: { updatedDrawing in
                        store.saveDrawing(updatedDrawing, for: note.id)
                    },
                    onRegionCaptured: { image in
                        isSnipMode = false
                        capturedAIImage = CapturedAIImage(image: image)
                    }
                )
                .ignoresSafeArea(.container, edges: .bottom)
                .navigationTitle(note.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItemGroup(placement: .navigationBarLeading) {
                        Button {
                            canvasController.undo()
                        } label: {
                            Image(systemName: "arrow.uturn.backward")
                        }
                        .disabled(!canvasController.canUndo)
                        .help("Hoàn tác")

                        Button {
                            canvasController.redo()
                        } label: {
                            Image(systemName: "arrow.uturn.forward")
                        }
                        .disabled(!canvasController.canRedo)
                        .help("Làm lại")
                    }

                    ToolbarItemGroup(placement: .navigationBarTrailing) {
                        Button {
                            isSnipMode.toggle()
                        } label: {
                            Image(systemName: isSnipMode ? "xmark.circle.fill" : "sparkles")
                                .foregroundStyle(isSnipMode ? Color.red : Color.purple)
                        }
                        .help(isSnipMode ? "Thoát chế độ khoanh vùng" : "Khoanh vùng copy & hỏi AI")

                        Button {
                            pencilOnly.toggle()
                        } label: {
                            Image(systemName: pencilOnly ? "pencil.tip.crop.circle.fill" : "hand.draw")
                                .foregroundStyle(pencilOnly ? Color.accentColor : Color.orange)
                        }
                        .help(pencilOnly ? "Chỉ vẽ bằng Apple Pencil (ngón tay để cuộn)" : "Vẽ bằng cả ngón tay & Apple Pencil")

                        Button {
                            canvasController.toggleToolPicker()
                        } label: {
                            Image(systemName: canvasController.isToolPickerVisible ? "pencil.and.outline" : "pencil.slash")
                        }
                        .help("Ẩn / hiện hộp bút")

                        Button {
                            addPage(to: note)
                        } label: {
                            Image(systemName: "doc.badge.plus")
                        }
                        .help("Thêm trang mới")

                        Menu {
                            Button {
                                draftTitle = note.title
                                showRenameAlert = true
                            } label: {
                                Label("Đổi tên ghi chú", systemImage: "pencil")
                            }

                            Menu {
                                ForEach(PaperTemplate.allCases) { tpl in
                                    Button {
                                        var updated = note
                                        updated.template = tpl
                                        store.updateNote(updated)
                                    } label: {
                                        if note.template == tpl {
                                            Label(tpl.displayName, systemImage: "checkmark")
                                        } else {
                                            Label(tpl.displayName, systemImage: tpl.systemImage)
                                        }
                                    }
                                }
                            } label: {
                                Label("Mẫu giấy (\(note.template.displayName))", systemImage: "doc.plaintext")
                            }

                            Menu {
                                Button {
                                    var updated = note
                                    updated.subjectId = nil
                                    store.updateNote(updated)
                                } label: {
                                    Label("Chưa phân loại", systemImage: note.subjectId == nil ? "checkmark" : "tray")
                                }

                                ForEach(store.subjects) { subject in
                                    Button {
                                        var updated = note
                                        updated.subjectId = subject.id
                                        store.updateNote(updated)
                                    } label: {
                                        Label(subject.name, systemImage: note.subjectId == subject.id ? "checkmark" : subject.icon)
                                    }
                                }
                            } label: {
                                Label("Chuyển thư mục", systemImage: "folder")
                            }

                            Divider()

                            Button {
                                canvasController.resetZoom()
                            } label: {
                                Label("Vừa chiều ngang trang", systemImage: "arrow.up.left.and.down.right.magnifyingglass")
                            }

                            Button {
                                exportPDF(for: note)
                            } label: {
                                Label("Xuất & chia sẻ PDF", systemImage: "square.and.arrow.up")
                            }

                            Divider()

                            Button(role: .destructive) {
                                showClearConfirm = true
                            } label: {
                                Label("Xóa toàn bộ nét viết", systemImage: "trash")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                    }
                }
                .alert("Đổi tên ghi chú", isPresented: $showRenameAlert) {
                    TextField("Tên ghi chú", text: $draftTitle)
                    Button("Hủy", role: .cancel) {}
                    Button("Lưu") {
                        let trimmed = draftTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty {
                            var updated = note
                            updated.title = trimmed
                            store.updateNote(updated)
                        }
                    }
                }
                .confirmationDialog(
                    "Xóa toàn bộ nét viết trên ghi chú này?",
                    isPresented: $showClearConfirm,
                    titleVisibility: .visible
                ) {
                    Button("Xóa hết nét viết", role: .destructive) {
                        canvasController.clearDrawing()
                    }
                    Button("Hủy", role: .cancel) {}
                }
                .sheet(isPresented: $showShareSheet) {
                    if let exportedPDFURL {
                        ShareSheet(items: [exportedPDFURL])
                    }
                }
                .sheet(item: $capturedAIImage) { item in
                    AskAISheetView(capturedImage: item.image)
                }
                .alert("Không thể xuất PDF", isPresented: Binding(
                    get: { exportErrorMessage != nil },
                    set: { if !$0 { exportErrorMessage = nil } }
                )) {
                    Button("Đóng", role: .cancel) {}
                } message: {
                    Text(exportErrorMessage ?? "")
                }
            } else {
                ContentUnavailablePlaceholder(
                    title: "Chưa chọn ghi chú",
                    subtitle: "Chọn một ghi chú ở danh sách bên trái hoặc tạo mới để bắt đầu viết bằng Apple Pencil."
                )
            }
        }
    }

    private func addPage(to note: NoteItem) {
        var updated = note
        updated.pageCount += 1
        store.updateNote(updated)
    }

    private func exportPDF(for note: NoteItem) {
        let drawing = canvasController.currentDrawing()
        store.saveDrawing(drawing, for: note.id)
        do {
            let url = try PDFExporter.exportNoteToPDF(
                title: note.title,
                drawing: drawing,
                template: note.template,
                pageCount: note.pageCount,
                sourcePDFURL: note.hasPDF ? store.pdfURL(for: note.id) : nil
            )
            exportedPDFURL = url
            showShareSheet = true
        } catch {
            exportErrorMessage = error.localizedDescription
        }
    }
}

struct ContentUnavailablePlaceholder: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "pencil.and.outline")
                .font(.system(size: 52))
                .foregroundStyle(.secondary)
            Text(title)
                .font(.title2.weight(.semibold))
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 340)
        }
        .padding()
    }
}
