import PencilKit
import PhotosUI
import SwiftUI
import UIKit

struct CapturedAIImage: Identifiable {
    let id = UUID()
    let image: UIImage
}

struct NoteEditorView: View {
    @EnvironmentObject private var store: NoteStore
    let noteId: UUID
    let onClose: () -> Void

    @StateObject private var canvasController = NoteCanvasController()
    @StateObject private var secondaryCanvasController = NoteCanvasController()
    @StateObject private var audioService = AudioRecorderService()

    // Tool & drawing state
    @State private var toolMode: EditorToolMode = .pen
    @State private var previousToolMode: EditorToolMode = .pen
    @State private var penStyle: PenStyle = .ballpoint
    @State private var pencilOnly: Bool = true
    @State private var penColorHex: String = "#1C1C1E"
    @State private var penWidth: CGFloat = 3.5
    @State private var penOpacity: CGFloat = 1.0
    @State private var highlighterColorHex: String = "#FFE600"
    @State private var highlighterWidth: CGFloat = 20.0
    @State private var highlighterOpacity: CGFloat = 0.35
    @State private var autoReturnFromEraser: Bool = true
    @State private var favoritePens: [FavoritePenPreset] = FavoritePenPreset.defaults
    @State private var showFavoritesStrip: Bool = true
    @State private var showLassoTool: Bool = true
    @State private var showTextTool: Bool = true
    @State private var showPhotoTool: Bool = true
    @State private var showHandTool: Bool = true
    @State private var overlays: NoteOverlayData = NoteOverlayData()
    @State private var secondaryOverlays: NoteOverlayData = NoteOverlayData()

    // Multi-note Split View
    @State private var secondaryNoteId: UUID?
    @State private var showSplitNotePicker: Bool = false

    // Apple Pencil Pro Squeeze & Double-Tap UI
    @State private var showSqueezePalette: Bool = false
    @State private var squeezeAnchorPoint: CGPoint = CGPoint(x: 420, y: 360)
    @State private var pencilGestureToast: String?

    // Popovers, panels & sheets
    @State private var showPenPopover: Bool = false
    @State private var showHighlighterPopover: Bool = false
    @State private var showEraserPopover: Bool = false
    @State private var showPaperPopover: Bool = false
    @State private var showPageManager: Bool = false
    @State private var showAudioBar: Bool = false
    @State private var selectedPhotoItem: PhotosPickerItem?

    @State private var capturedAIImage: CapturedAIImage?
    @State private var copiedImagePreview: UIImage?
    @State private var savedToPhotosToast: Bool = false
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
                VStack(spacing: 0) {
                    notabilityTopBar(for: note)

                    if showFavoritesStrip {
                        notabilityFavoritesBar
                    }

                    if showAudioBar || audioService.isRecording || audioService.isPlaying {
                        audioControlBar(for: note)
                    }

                    if let copiedImg = copiedImagePreview {
                        copiedImageActionBar(image: copiedImg, note: note)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    HStack(spacing: 0) {
                        GeometryReader { geo in
                            ZStack {
                                HStack(spacing: 0) {
                                    NoteCanvasRepresentable(
                                        noteId: note.id,
                                        template: note.template,
                                        paperColor: note.paperColor,
                                        pageCount: note.pageCount,
                                        pdfURL: note.hasPDF ? store.pdfURL(for: note.id) : nil,
                                        pencilOnly: pencilOnly,
                                        toolMode: toolMode,
                                        penStyle: penStyle,
                                        penColorHex: penColorHex,
                                        penWidth: penWidth,
                                        penOpacity: penOpacity,
                                        highlighterColorHex: highlighterColorHex,
                                        highlighterWidth: highlighterWidth,
                                        highlighterOpacity: highlighterOpacity,
                                        overlays: overlays,
                                        loadPageDrawings: { frames in
                                            store.loadPageDrawings(for: note.id, pageFrames: frames)
                                        },
                                        loadImage: { filename in store.loadInsertedImage(filename: filename, for: note.id) },
                                        controller: canvasController,
                                        onPageDrawingChanged: { updatedDrawing, pageIndex in
                                            store.savePageDrawing(updatedDrawing, pageIndex: pageIndex, for: note.id)
                                        },
                                        onToolStrokeEnded: {
                                            handleStrokeEnded()
                                        },
                                        onOverlaysChanged: { updatedOverlays in
                                            overlays = updatedOverlays
                                            store.saveOverlays(updatedOverlays, for: note.id)
                                        },
                                        onCanvasTappedForText: { point in
                                            addTextBox(at: point, note: note)
                                        },
                                        onImageCopied: { image in
                                            toolMode = .pen
                                            savedToPhotosToast = false
                                            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                                copiedImagePreview = image
                                            }
                                        },
                                        onRegionCaptured: { image in
                                            toolMode = .pen
                                            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                                capturedAIImage = CapturedAIImage(image: image)
                                            }
                                        },
                                        onPencilDoubleTap: {
                                            handlePencilDoubleTap()
                                        },
                                        onPencilSqueeze: { location in
                                            handlePencilSqueeze(at: location, in: geo.size)
                                        }
                                    )
                                    .ignoresSafeArea(.container, edges: .bottom)

                                    if let secId = secondaryNoteId,
                                       let secNote = store.notes.first(where: { $0.id == secId }) {
                                        Divider()
                                            .frame(width: 3)
                                            .background(Color.blue.opacity(0.25))

                                        VStack(spacing: 0) {
                                            HStack(spacing: 8) {
                                                Image(systemName: secNote.hasPDF ? "doc.richtext.fill" : secNote.template.systemImage)
                                                    .font(.caption)
                                                    .foregroundStyle(secNote.hasPDF ? .red : .blue)
                                                Text(secNote.title)
                                                    .font(.caption.weight(.semibold))
                                                    .lineLimit(1)
                                                Spacer()
                                                Button {
                                                    showSplitNotePicker = true
                                                } label: {
                                                    Text("Đổi tài liệu")
                                                        .font(.caption2.weight(.medium))
                                                }
                                                .buttonStyle(.bordered)
                                                .controlSize(.mini)

                                                Button {
                                                    withAnimation { secondaryNoteId = nil }
                                                } label: {
                                                    Image(systemName: "xmark.circle.fill")
                                                        .foregroundStyle(.secondary)
                                                }
                                            }
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(Color(.secondarySystemBackground))

                                            NoteCanvasRepresentable(
                                                noteId: secNote.id,
                                                template: secNote.template,
                                                paperColor: secNote.paperColor,
                                                pageCount: secNote.pageCount,
                                                pdfURL: secNote.hasPDF ? store.pdfURL(for: secNote.id) : nil,
                                                pencilOnly: pencilOnly,
                                                toolMode: toolMode,
                                                penStyle: penStyle,
                                                penColorHex: penColorHex,
                                                penWidth: penWidth,
                                                penOpacity: penOpacity,
                                                highlighterColorHex: highlighterColorHex,
                                                highlighterWidth: highlighterWidth,
                                                highlighterOpacity: highlighterOpacity,
                                                overlays: secondaryOverlays,
                                                loadPageDrawings: { frames in
                                                    store.loadPageDrawings(for: secNote.id, pageFrames: frames)
                                                },
                                                loadImage: { filename in store.loadInsertedImage(filename: filename, for: secNote.id) },
                                                controller: secondaryCanvasController,
                                                onPageDrawingChanged: { updatedDrawing, pageIndex in
                                                    store.savePageDrawing(updatedDrawing, pageIndex: pageIndex, for: secNote.id)
                                                },
                                                onToolStrokeEnded: {
                                                    handleStrokeEnded()
                                                },
                                                onOverlaysChanged: { updatedOverlays in
                                                    secondaryOverlays = updatedOverlays
                                                    store.saveOverlays(updatedOverlays, for: secNote.id)
                                                },
                                                onCanvasTappedForText: { _ in },
                                                onImageCopied: { image in
                                                    toolMode = .pen
                                                    savedToPhotosToast = false
                                                    withAnimation { copiedImagePreview = image }
                                                },
                                                onRegionCaptured: { image in
                                                    toolMode = .pen
                                                    withAnimation { capturedAIImage = CapturedAIImage(image: image) }
                                                },
                                                onPencilDoubleTap: {
                                                    handlePencilDoubleTap()
                                                },
                                                onPencilSqueeze: { location in
                                                    handlePencilSqueeze(at: location, in: geo.size)
                                                }
                                            )
                                            .ignoresSafeArea(.container, edges: .bottom)
                                        }
                                        .onAppear {
                                            secondaryOverlays = store.loadOverlays(for: secNote.id)
                                        }
                                    }
                                }

                                // Apple Pencil Pro Double-Tap visual feedback pill
                                if let toast = pencilGestureToast {
                                    VStack {
                                        HStack(spacing: 8) {
                                            Image(systemName: "applepencil.gen2")
                                            Text(toast)
                                                .font(.subheadline.weight(.semibold))
                                        }
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 9)
                                        .background(.ultraThinMaterial)
                                        .clipShape(Capsule())
                                        .shadow(color: .black.opacity(0.14), radius: 10, x: 0, y: 4)
                                        .padding(.top, 16)
                                        Spacer()
                                    }
                                    .allowsHitTesting(false)
                                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
                                }

                                // Apple Pencil Pro Squeeze Curved Radial Arc Menu
                                if showSqueezePalette {
                                    Color.black.opacity(0.05)
                                        .ignoresSafeArea()
                                        .onTapGesture {
                                            withAnimation(.easeOut(duration: 0.16)) {
                                                showSqueezePalette = false
                                            }
                                        }

                                    SqueezeArcPaletteView(
                                        toolMode: $toolMode,
                                        penStyle: $penStyle,
                                        penColorHex: $penColorHex,
                                        highlighterColorHex: $highlighterColorHex,
                                        canUndo: canvasController.canUndo,
                                        canRedo: canvasController.canRedo,
                                        onUndo: { canvasController.undo() },
                                        onRedo: { canvasController.redo() },
                                        onClose: {
                                            withAnimation(.easeOut(duration: 0.16)) {
                                                showSqueezePalette = false
                                            }
                                        }
                                    )
                                    .position(
                                        x: min(max(180, squeezeAnchorPoint.x), max(180, geo.size.width - 180)),
                                        y: min(max(120, squeezeAnchorPoint.y - 75), max(120, geo.size.height - 120))
                                    )
                                    .transition(.scale(scale: 0.85).combined(with: .opacity))
                                }

                                // Floating Resizable & Draggable Gemini AI Window
                                if let aiItem = capturedAIImage {
                                    FloatingAIWindowView(
                                        capturedImage: aiItem.image,
                                        containerSize: geo.size,
                                        onClose: {
                                            withAnimation(.easeOut(duration: 0.18)) {
                                                capturedAIImage = nil
                                            }
                                        }
                                    )
                                    .transition(.scale(scale: 0.92).combined(with: .opacity))
                                }
                            }
                        }

                        if showPageManager {
                            pageManagerDrawer(for: note)
                                .transition(.move(edge: .trailing))
                        }
                    }
                }
                .background(Color(.systemGroupedBackground))
                .onAppear {
                    overlays = store.loadOverlays(for: note.id)
                    audioService.configure(url: store.audioURL(for: note.id))
                    showAudioBar = audioService.hasRecording
                    if note.paperColor.isDark && penColorHex == "#1C1C1E" {
                        penColorHex = "#FFFFFF"
                    }
                }
                .onDisappear {
                    audioService.stopAll()
                }
                .onChange(of: selectedPhotoItem) { newItem in
                    guard let newItem else { return }
                    Task {
                        if let data = try? await newItem.loadTransferable(type: Data.self),
                           let uiImage = UIImage(data: data) {
                            let center = canvasController.visibleCenterPointInCanvas()
                            if let saved = store.saveInsertedImage(uiImage, for: note.id, at: center) {
                                overlays.images.append(saved)
                                store.saveOverlays(overlays, for: note.id)
                                toolMode = .hand
                            }
                        }
                        selectedPhotoItem = nil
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
                .sheet(isPresented: $showSplitNotePicker) {
                    splitNotePickerSheet(currentNoteId: note.id)
                }
                .alert("Thông báo", isPresented: Binding(
                    get: { exportErrorMessage != nil || audioService.errorMessage != nil },
                    set: {
                        if !$0 {
                            exportErrorMessage = nil
                            audioService.errorMessage = nil
                        }
                    }
                )) {
                    Button("Đóng", role: .cancel) {}
                } message: {
                    Text(exportErrorMessage ?? audioService.errorMessage ?? "")
                }
            } else {
                VStack(spacing: 12) {
                    Text("Không tìm thấy ghi chú")
                    Button("Quay lại thư viện", action: onClose)
                        .buttonStyle(.borderedProminent)
                }
            }
        }
    }

    // MARK: - Note+ / Notability-style Top Bar & Floating Tool Dock

    private func notabilityTopBar(for note: NoteItem) -> some View {
        HStack(spacing: 10) {
            // Left controls
            HStack(spacing: 4) {
                Button(action: onClose) {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.subheadline.weight(.semibold))
                        Text("Thư viện")
                            .font(.subheadline.weight(.medium))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color(.secondarySystemFill))
                    .clipShape(Capsule())
                }

                Button {
                    exportPDF(for: note)
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.body)
                        .frame(width: 32, height: 32)
                }
                .help("Xuất & chia sẻ PDF")

                Button {
                    canvasController.undo()
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.body)
                        .frame(width: 30, height: 32)
                }
                .disabled(!canvasController.canUndo)

                Button {
                    canvasController.redo()
                } label: {
                    Image(systemName: "arrow.uturn.forward")
                        .font(.body)
                        .frame(width: 30, height: 32)
                }
                .disabled(!canvasController.canRedo)
            }

            Spacer(minLength: 4)

            // Center Floating Notability Tool Dock
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    // Pen with active color badge
                    Button {
                        if toolMode == .pen {
                            showPenPopover = true
                        } else {
                            toolMode = .pen
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: penStyle.systemImage)
                                .font(.system(size: 16, weight: .semibold))
                            Circle()
                                .fill(Color(hex: penColorHex))
                                .frame(width: 9, height: 9)
                                .overlay(Circle().strokeBorder(.white.opacity(0.8), lineWidth: 1))
                        }
                        .foregroundStyle(toolMode == .pen ? .white : .primary)
                        .padding(.horizontal, 10)
                        .frame(height: 34)
                        .background(
                            toolMode == .pen
                                ? Color(hex: penColorHex == "#FFFFFF" ? "#007AFF" : penColorHex)
                                : Color.clear
                        )
                        .clipShape(Capsule())
                    }
                    .popover(isPresented: $showPenPopover) {
                        penSettingsPopover
                    }

                    // Highlighter with active color badge
                    Button {
                        if toolMode == .highlighter {
                            showHighlighterPopover = true
                        } else {
                            toolMode = .highlighter
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "highlighter")
                                .font(.system(size: 16, weight: .semibold))
                            Circle()
                                .fill(Color(hex: highlighterColorHex))
                                .frame(width: 9, height: 9)
                        }
                        .foregroundStyle(toolMode == .highlighter ? .black : .primary)
                        .padding(.horizontal, 10)
                        .frame(height: 34)
                        .background(toolMode == .highlighter ? Color(hex: highlighterColorHex) : Color.clear)
                        .clipShape(Capsule())
                    }
                    .popover(isPresented: $showHighlighterPopover) {
                        highlighterSettingsPopover
                    }

                    // Eraser
                    toolPillButton(
                        icon: "eraser.fill",
                        isActive: toolMode == .eraserObject || toolMode == .eraserPixel,
                        activeTint: .pink
                    ) {
                        if toolMode == .eraserObject || toolMode == .eraserPixel {
                            showEraserPopover = true
                        } else {
                            toolMode = .eraserObject
                        }
                    }
                    .popover(isPresented: $showEraserPopover) {
                        eraserSettingsPopover
                    }

                    // Lasso
                    if showLassoTool {
                        toolPillButton(
                            icon: "lasso",
                            isActive: toolMode == .lasso,
                            activeTint: .blue
                        ) {
                            toolMode = .lasso
                        }
                    }

                    // Text Box
                    if showTextTool {
                        toolPillButton(
                            icon: "t.square",
                            isActive: toolMode == .text,
                            activeTint: .blue
                        ) {
                            toolMode = .text
                        }
                    }

                    // Insert Photo
                    if showPhotoTool {
                        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                            Image(systemName: "photo.badge.plus")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(.primary)
                                .frame(width: 34, height: 34)
                        }
                        .help("Chèn ảnh vào trang")
                    }

                    // Hand / Pan
                    if showHandTool {
                        toolPillButton(
                            icon: "hand.raised.fill",
                            isActive: toolMode == .hand,
                            activeTint: .teal
                        ) {
                            toolMode = .hand
                        }
                    }

                    // Toggle Notability Favorite Pens Bar
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            showFavoritesStrip.toggle()
                        }
                    } label: {
                        Image(systemName: showFavoritesStrip ? "star.fill" : "star")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(showFavoritesStrip ? .orange : .secondary)
                            .frame(width: 30, height: 34)
                    }
                    .help("Hiện / ẩn thanh bút yêu thích")

                    Divider()
                        .frame(height: 20)
                        .padding(.horizontal, 3)

                    // Bút chụp ảnh (Image Copy Pen)
                    Button {
                        toolMode = (toolMode == .copyImage) ? .pen : .copyImage
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: toolMode == .copyImage ? "xmark" : "crop")
                                .font(.system(size: 14, weight: .semibold))
                            Text("Ảnh")
                                .font(.caption.weight(.semibold))
                        }
                        .foregroundStyle(toolMode == .copyImage ? .white : .blue)
                        .padding(.horizontal, 9)
                        .frame(height: 32)
                        .background(toolMode == .copyImage ? Color.blue : Color.blue.opacity(0.12))
                        .clipShape(Capsule())
                    }
                    .help("Bút chụp ảnh (khoanh vùng cắt & copy)")

                    // Bút AI (Pop up đăng nhập Gemini trực tiếp)
                    Button {
                        toolMode = (toolMode == .snipAI) ? .pen : .snipAI
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: toolMode == .snipAI ? "xmark" : "sparkles")
                                .font(.system(size: 14, weight: .semibold))
                            Text("AI")
                                .font(.caption.weight(.bold))
                        }
                        .foregroundStyle(toolMode == .snipAI ? .white : .purple)
                        .padding(.horizontal, 10)
                        .frame(height: 32)
                        .background(toolMode == .snipAI ? Color.purple : Color.purple.opacity(0.14))
                        .clipShape(Capsule())
                    }
                    .help("Bút AI (khoanh vùng & đăng nhập Gemini)")
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.08), radius: 6, x: 0, y: 2)
            }
            .fixedSize(horizontal: true, vertical: false)

            Spacer(minLength: 4)

            // Right controls: Split View, Mic, Paper Settings, Page Manager
            HStack(spacing: 6) {
                Button {
                    if secondaryNoteId != nil {
                        withAnimation { secondaryNoteId = nil }
                    } else {
                        showSplitNotePicker = true
                    }
                } label: {
                    Image(systemName: secondaryNoteId != nil ? "rectangle.split.2x1.fill" : "rectangle.split.2x1")
                        .font(.body)
                        .foregroundStyle(secondaryNoteId != nil ? .blue : .primary)
                        .frame(width: 32, height: 34)
                }
                .help("Mở song song 2 tài liệu (PDF / Giấy note)")

                Button {
                    audioService.toggleRecording { saved in
                        if saved {
                            store.setHasAudio(true, for: note.id)
                            showAudioBar = true
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: audioService.isRecording ? "stop.circle.fill" : "mic.fill")
                            .foregroundStyle(audioService.isRecording ? .red : (audioService.hasRecording ? .blue : .primary))
                        if audioService.isRecording {
                            Text(AudioRecorderService.formatTime(audioService.currentTime))
                                .font(.caption.monospacedDigit().weight(.semibold))
                                .foregroundStyle(.red)
                        }
                    }
                    .padding(.horizontal, audioService.isRecording ? 8 : 6)
                    .frame(height: 34)
                    .background(audioService.isRecording ? Color.red.opacity(0.12) : Color.clear)
                    .clipShape(Capsule())
                }
                .help("Ghi âm bài giảng")

                if audioService.hasRecording && !audioService.isRecording {
                    Button {
                        withAnimation { showAudioBar.toggle() }
                    } label: {
                        Image(systemName: "waveform")
                            .foregroundStyle(showAudioBar ? .blue : .secondary)
                            .frame(width: 30, height: 34)
                    }
                    .help("Hiện / ẩn thanh phát ghi âm")
                }

                Button {
                    showPaperPopover = true
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.title3)
                        .frame(width: 34, height: 34)
                }
                .popover(isPresented: $showPaperPopover) {
                    paperAndNoteSettingsPopover(for: note)
                }

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showPageManager.toggle()
                    }
                } label: {
                    Image(systemName: showPageManager ? "sidebar.right" : "rectangle.stack")
                        .font(.body)
                        .foregroundStyle(showPageManager ? .blue : .primary)
                        .frame(width: 34, height: 34)
                }
                .help("Quản lý trang")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color(.systemBackground))
        .overlay(alignment: .bottom) {
            Divider()
        }
    }

    private func toolPillButton(
        icon: String,
        isActive: Bool,
        activeTint: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: isActive ? .bold : .medium))
                .foregroundStyle(isActive ? .white : (icon == "sparkles" ? .purple : .primary))
                .frame(width: 38, height: 34)
                .background(isActive ? activeTint : Color.clear)
                .clipShape(Capsule())
        }
    }

    // MARK: - Notability Favorite Pens Bar

    private var notabilityFavoritesBar: some View {
        HStack(spacing: 10) {
            Text("Bút nhanh")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(favoritePens) { preset in
                        let isSelected = preset.isHighlighter
                            ? (toolMode == .highlighter && highlighterColorHex == preset.colorHex)
                            : (toolMode == .pen && penStyle == preset.style && penColorHex == preset.colorHex && abs(penWidth - CGFloat(preset.width)) < 0.4)

                        Button {
                            if preset.isHighlighter {
                                highlighterColorHex = preset.colorHex
                                highlighterWidth = CGFloat(preset.width)
                                highlighterOpacity = CGFloat(preset.opacity)
                                toolMode = .highlighter
                            } else {
                                penStyle = preset.style
                                penColorHex = preset.colorHex
                                penWidth = CGFloat(preset.width)
                                penOpacity = CGFloat(preset.opacity)
                                toolMode = .pen
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: preset.isHighlighter ? "highlighter" : preset.style.systemImage)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(Color(hex: preset.colorHex == "#FFFFFF" ? "#007AFF" : preset.colorHex))

                                Circle()
                                    .fill(Color(hex: preset.colorHex))
                                    .frame(
                                        width: preset.isHighlighter ? 12 : min(12, max(4, CGFloat(preset.width) + 2)),
                                        height: preset.isHighlighter ? 12 : min(12, max(4, CGFloat(preset.width) + 2))
                                    )
                                    .overlay(
                                        Circle().strokeBorder(preset.colorHex == "#FFFFFF" ? Color.gray : Color.clear, lineWidth: 0.8)
                                    )
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(isSelected ? Color.accentColor.opacity(0.16) : Color(.secondarySystemFill))
                            .clipShape(Capsule())
                            .overlay(
                                Capsule()
                                    .strokeBorder(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.5)
                            )
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                favoritePens.removeAll { $0.id == preset.id }
                            } label: {
                                Label("Xóa khỏi Bút nhanh", systemImage: "trash")
                            }
                        }
                    }

                    // Add current pen/highlighter to Favorites
                    Button {
                        let newPreset = FavoritePenPreset(
                            style: penStyle,
                            colorHex: (toolMode == .highlighter) ? highlighterColorHex : penColorHex,
                            width: Double((toolMode == .highlighter) ? highlighterWidth : penWidth),
                            opacity: Double((toolMode == .highlighter) ? highlighterOpacity : penOpacity),
                            isHighlighter: (toolMode == .highlighter)
                        )
                        favoritePens.append(newPreset)
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .font(.subheadline)
                            .foregroundStyle(.blue)
                            .padding(.horizontal, 4)
                    }
                    .help("Lưu bút hiện tại vào thanh Bút nhanh")
                }
            }

            Spacer()

            // Quick 1-tap stroke weights for current pen
            if toolMode == .pen {
                HStack(spacing: 6) {
                    ForEach([1.5, 3.0, 5.0, 8.0], id: \.self) { size in
                        let selected = abs(penWidth - CGFloat(size)) < 0.7
                        Button {
                            penWidth = CGFloat(size)
                        } label: {
                            Circle()
                                .fill(selected ? Color(hex: penColorHex == "#FFFFFF" ? "#007AFF" : penColorHex) : Color.secondary.opacity(0.45))
                                .frame(width: CGFloat(size) + 4, height: CGFloat(size) + 4)
                                .frame(width: 24, height: 24)
                                .background(selected ? Color.accentColor.opacity(0.14) : Color.clear)
                                .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(Color(.systemBackground).opacity(0.96))
        .overlay(alignment: .bottom) {
            Divider()
        }
    }

    // MARK: - Copied Image Quick Action Bar

    private func copiedImageActionBar(image: UIImage, note: NoteItem) -> some View {
        HStack(spacing: 12) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: 44, height: 36)
                .background(Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(Color.secondary.opacity(0.3), lineWidth: 1)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(savedToPhotosToast ? "Đã lưu vào Thư viện ảnh iPad!" : "Đã sao chép ảnh vào Clipboard!")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("Bạn có thể dán sang app khác hoặc thao tác nhanh:")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                let center = canvasController.visibleCenterPointInCanvas()
                if let saved = store.saveInsertedImage(image, for: note.id, at: center) {
                    overlays.images.append(saved)
                    store.saveOverlays(overlays, for: note.id)
                    toolMode = .hand
                }
                withAnimation { copiedImagePreview = nil }
            } label: {
                Label("Dán vào trang", systemImage: "doc.on.clipboard.fill")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.borderedProminent)
            .tint(.blue)

            Button {
                UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
                savedToPhotosToast = true
            } label: {
                Label("Lưu ảnh", systemImage: "square.and.arrow.down")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.bordered)

            Button {
                let img = image
                copiedImagePreview = nil
                capturedAIImage = CapturedAIImage(image: img)
            } label: {
                Label("Hỏi AI", systemImage: "sparkles")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.bordered)
            .tint(.purple)

            Button {
                withAnimation { copiedImagePreview = nil }
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
                    .font(.title3)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color.blue.opacity(0.08))
        .overlay(alignment: .bottom) {
            Divider()
        }
    }

    // MARK: - Audio Playback Bar

    private func audioControlBar(for note: NoteItem) -> some View {
        HStack(spacing: 12) {
            if audioService.isRecording {
                Circle()
                    .fill(.red)
                    .frame(width: 10, height: 10)
                Text("Đang ghi âm bài giảng...")
                    .font(.subheadline.weight(.medium))
                Spacer()
                Text(AudioRecorderService.formatTime(audioService.currentTime))
                    .font(.subheadline.monospacedDigit().weight(.semibold))
                Button("Dừng") {
                    audioService.stopRecording()
                    if audioService.hasRecording {
                        store.setHasAudio(true, for: note.id)
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
            } else if audioService.hasRecording {
                Button {
                    audioService.togglePlayback()
                } label: {
                    Image(systemName: audioService.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.title2)
                        .foregroundStyle(.blue)
                }

                Text(AudioRecorderService.formatTime(audioService.currentTime))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)

                Slider(
                    value: Binding(
                        get: { audioService.currentTime },
                        set: { audioService.seek(to: $0) }
                    ),
                    in: 0...max(1, audioService.duration)
                )
                .tint(.blue)

                Text(AudioRecorderService.formatTime(audioService.duration))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)

                Button {
                    audioService.cyclePlaybackRate()
                } label: {
                    Text(String(format: "%.2gx", audioService.playbackRate))
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.blue.opacity(0.12))
                        .clipShape(Capsule())
                }

                Button(role: .destructive) {
                    audioService.stopAll()
                    store.deleteAudio(for: note.id)
                    audioService.refreshFileStatus()
                    showAudioBar = false
                } label: {
                    Image(systemName: "trash")
                        .font(.subheadline)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color(.secondarySystemBackground))
        .overlay(alignment: .bottom) {
            Divider()
        }
    }

    // MARK: - Tool Popovers

    private var penSettingsPopover: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Kiểu bút & Nét (Notability)")
                .font(.headline)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(PenStyle.allCases) { style in
                    Button {
                        penStyle = style
                        toolMode = .pen
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: style.systemImage)
                            Text(style.displayName)
                                .font(.caption.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(penStyle == style ? Color.blue.opacity(0.16) : Color(.secondarySystemFill))
                        .foregroundStyle(penStyle == style ? .blue : .primary)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }

            Text("Độ dày nét")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                ForEach([1.5, 2.5, 4.0, 6.0, 8.5, 11.0], id: \.self) { size in
                    let selected = abs(penWidth - CGFloat(size)) < 0.6
                    Circle()
                        .fill(Color(hex: penColorHex == "#FFFFFF" ? "#007AFF" : penColorHex))
                        .frame(width: CGFloat(size) + 5, height: CGFloat(size) + 5)
                        .frame(width: 34, height: 34)
                        .background(selected ? Color.accentColor.opacity(0.18) : Color(.secondarySystemFill))
                        .clipShape(Circle())
                        .overlay(
                            Circle().strokeBorder(selected ? Color.accentColor : Color.clear, lineWidth: 2)
                        )
                        .onTapGesture {
                            penWidth = CGFloat(size)
                            toolMode = .pen
                        }
                }
            }

            Text("Màu mực")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                ForEach(SubjectPalette.inkColors, id: \.self) { hex in
                    Circle()
                        .fill(Color(hex: hex).opacity(penOpacity))
                        .frame(width: 30, height: 30)
                        .overlay {
                            Circle()
                                .strokeBorder(hex == "#FFFFFF" ? Color.gray : Color.clear, lineWidth: 1)
                            if penColorHex == hex {
                                Circle()
                                    .strokeBorder(Color.accentColor, lineWidth: 3)
                                    .padding(-3)
                            }
                        }
                        .onTapGesture {
                            penColorHex = hex
                            toolMode = .pen
                        }
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Đậm nhạt (Opacity)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(penOpacity * 100))%")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(value: $penOpacity, in: 0.2...1.0, step: 0.05)
            }
        }
        .padding(16)
        .frame(width: 310)
    }

    // MARK: - Apple Pencil Pro Squeeze Quick Palette

    private var squeezeQuickPaletteView: some View {
        VStack(spacing: 12) {
            HStack {
                Label("Apple Pencil Pro", systemImage: "applepencil.gen2")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                Spacer()
                HStack(spacing: 10) {
                    Button {
                        canvasController.undo()
                    } label: {
                        Image(systemName: "arrow.uturn.backward.circle.fill")
                            .font(.title3)
                    }
                    .disabled(!canvasController.canUndo)

                    Button {
                        canvasController.redo()
                    } label: {
                        Image(systemName: "arrow.uturn.forward.circle.fill")
                            .font(.title3)
                    }
                    .disabled(!canvasController.canRedo)
                }
            }

            // Row 1: Pen Styles + Highlighter
            HStack(spacing: 8) {
                ForEach(PenStyle.allCases) { style in
                    squeezeToolItem(
                        icon: style.systemImage,
                        label: style.displayName,
                        active: toolMode == .pen && penStyle == style,
                        tint: .blue
                    ) {
                        penStyle = style
                        toolMode = .pen
                        showSqueezePalette = false
                    }
                }
                squeezeToolItem(
                    icon: "highlighter",
                    label: "Dạ quang",
                    active: toolMode == .highlighter,
                    tint: .orange
                ) {
                    toolMode = .highlighter
                    showSqueezePalette = false
                }
            }

            // Row 2: Eraser, Lasso, Text, Crop, AI
            HStack(spacing: 8) {
                squeezeToolItem(
                    icon: "eraser.fill",
                    label: "Tẩy",
                    active: toolMode == .eraserObject || toolMode == .eraserPixel,
                    tint: .pink
                ) {
                    toolMode = .eraserObject
                    showSqueezePalette = false
                }
                squeezeToolItem(
                    icon: "lasso",
                    label: "Lasso",
                    active: toolMode == .lasso,
                    tint: .blue
                ) {
                    toolMode = .lasso
                    showSqueezePalette = false
                }
                squeezeToolItem(
                    icon: "t.square",
                    label: "Chữ",
                    active: toolMode == .text,
                    tint: .blue
                ) {
                    toolMode = .text
                    showSqueezePalette = false
                }
                squeezeToolItem(
                    icon: "crop",
                    label: "Cắt ảnh",
                    active: toolMode == .copyImage,
                    tint: .teal
                ) {
                    toolMode = .copyImage
                    showSqueezePalette = false
                }
                squeezeToolItem(
                    icon: "sparkles",
                    label: "Hỏi AI",
                    active: toolMode == .snipAI,
                    tint: .purple
                ) {
                    toolMode = .snipAI
                    showSqueezePalette = false
                }
            }

            Divider()

            // Row 3: Quick Ink Colors
            HStack(spacing: 12) {
                ForEach(SubjectPalette.inkColors, id: \.self) { hex in
                    Circle()
                        .fill(Color(hex: hex))
                        .frame(width: 28, height: 28)
                        .overlay {
                            Circle()
                                .strokeBorder(hex == "#FFFFFF" ? Color.gray : Color.clear, lineWidth: 1)
                            if penColorHex == hex {
                                Circle()
                                    .strokeBorder(Color.accentColor, lineWidth: 3)
                                    .padding(-3)
                            }
                        }
                        .onTapGesture {
                            penColorHex = hex
                            toolMode = .pen
                            showSqueezePalette = false
                        }
                }
            }
        }
        .padding(16)
        .frame(width: 360)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay(
            RoundedRectangle(cornerRadius: 22)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.22), radius: 20, x: 0, y: 8)
    }

    private func squeezeToolItem(
        icon: String,
        label: String,
        active: Bool,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                Text(label)
                    .font(.system(size: 10, weight: .medium))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(active ? tint : Color(.secondarySystemFill))
            .foregroundStyle(active ? .white : .primary)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }

    private var highlighterSettingsPopover: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Bút dạ quang (Highlighter)")
                .font(.headline)

            HStack(spacing: 12) {
                ForEach(SubjectPalette.highlighterColors, id: \.self) { hex in
                    Circle()
                        .fill(Color(hex: hex))
                        .frame(width: 32, height: 32)
                        .overlay {
                            if highlighterColorHex == hex {
                                Circle()
                                    .strokeBorder(Color.accentColor, lineWidth: 3)
                                    .padding(-3)
                            }
                        }
                        .onTapGesture {
                            highlighterColorHex = hex
                            toolMode = .highlighter
                        }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Độ rộng nét")
                        .font(.subheadline)
                    Spacer()
                    Text("\(Int(highlighterWidth)) pt")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(value: $highlighterWidth, in: 10...36, step: 2)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Đậm nhạt (Opacity)")
                        .font(.subheadline)
                    Spacer()
                    Text("\(Int(highlighterOpacity * 100))%")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(value: $highlighterOpacity, in: 0.15...0.75, step: 0.05)
            }
        }
        .padding(16)
        .frame(width: 260)
    }

    private var eraserSettingsPopover: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Chế độ Tẩy")
                .font(.headline)

            Picker("Kiểu tẩy", selection: $toolMode) {
                Text("Tẩy nguyên nét").tag(EditorToolMode.eraserObject)
                Text("Tẩy từng phần").tag(EditorToolMode.eraserPixel)
            }
            .pickerStyle(.segmented)

            Toggle(isOn: $autoReturnFromEraser) {
                Text("Tẩy xong tự về bút chính")
                    .font(.subheadline)
            }

            Divider()

            Button(role: .destructive) {
                showEraserPopover = false
                showClearConfirm = true
            } label: {
                Label("Xóa toàn bộ nét viết", systemImage: "trash")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
        .padding(16)
        .frame(width: 260)
    }

    private func paperAndNoteSettingsPopover(for note: NoteItem) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(note.title)
                    .font(.headline)
                    .lineLimit(1)
                Spacer()
                Button("Đổi tên") {
                    showPaperPopover = false
                    draftTitle = note.title
                    showRenameAlert = true
                }
                .font(.caption.weight(.semibold))
            }

            Divider()

            Toggle(isOn: $pencilOnly) {
                Label("Chỉ vẽ bằng Apple Pencil", systemImage: "pencil.tip.crop.circle")
                    .font(.subheadline)
            }

            Button {
                canvasController.toggleSystemToolPicker()
            } label: {
                Label(
                    canvasController.isSystemToolPickerVisible ? "Ẩn hộp bút Apple (Thước kẻ)" : "Hiện hộp bút Apple (Thước kẻ)",
                    systemImage: "ruler"
                )
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.bordered)

            Divider()

            Text("Màu nền giấy (\(PaperColor.allCases.count) màu)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(PaperColor.allCases) { color in
                        VStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(color.swiftUIColor)
                                .frame(width: 44, height: 32)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .strokeBorder(note.paperColor == color ? Color.blue : Color.gray.opacity(0.35), lineWidth: note.paperColor == color ? 2.5 : 1)
                                )
                            Text(color.displayName)
                                .font(.caption2)
                                .lineLimit(1)
                        }
                        .onTapGesture {
                            var updated = note
                            updated.paperColor = color
                            store.updateNote(updated)
                            if color.isDark && penColorHex == "#1C1C1E" {
                                penColorHex = "#FFFFFF"
                            } else if !color.isDark && penColorHex == "#FFFFFF" {
                                penColorHex = "#1C1C1E"
                            }
                        }
                    }
                }
            }

            Text("Mẫu giấy take note (\(PaperTemplate.allCases.count) mẫu)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(PaperTemplate.allCases) { tpl in
                        Button {
                            var updated = note
                            updated.template = tpl
                            store.updateNote(updated)
                        } label: {
                            Label(tpl.displayName, systemImage: tpl.systemImage)
                                .font(.caption.weight(.medium))
                                .lineLimit(1)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7)
                                .padding(.horizontal, 6)
                                .background(note.template == tpl ? Color.blue.opacity(0.15) : Color(.secondarySystemFill))
                                .foregroundStyle(note.template == tpl ? .blue : .primary)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
            }
            .frame(maxHeight: 200)

            Divider()

            Text("Tùy chỉnh thanh công cụ")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            VStack(spacing: 6) {
                Toggle("Hiện thanh Bút nhanh", isOn: $showFavoritesStrip)
                Toggle("Hiện công cụ Lasso", isOn: $showLassoTool)
                Toggle("Hiện công cụ Chữ (T)", isOn: $showTextTool)
                Toggle("Hiện nút Chèn Ảnh", isOn: $showPhotoTool)
                Toggle("Hiện công cụ Bàn tay", isOn: $showHandTool)
            }
            .font(.caption)

            Divider()

            Button {
                showPaperPopover = false
                canvasController.resetZoom()
            } label: {
                Label("Vừa chiều ngang trang", systemImage: "arrow.up.left.and.down.right.magnifyingglass")
                    .font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(16)
        .frame(width: 290)
    }

    // MARK: - Right Page Manager Drawer

    private func pageManagerDrawer(for note: NoteItem) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text("Trang (\(note.pageCount))")
                    .font(.subheadline.weight(.bold))
                Spacer()
                Button {
                    var updated = note
                    updated.pageCount += 1
                    store.updateNote(updated)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        canvasController.scrollToPage(updated.pageCount - 1)
                    }
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .foregroundStyle(.blue)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)

            Divider()

            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(0..<note.pageCount, id: \.self) { index in
                        Button {
                            canvasController.scrollToPage(index)
                        } label: {
                            VStack(spacing: 6) {
                                RoundedRectangle(cornerRadius: 6)
                                    .fill(note.paperColor.swiftUIColor)
                                    .frame(width: 96, height: 128)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6)
                                            .strokeBorder(Color.secondary.opacity(0.3), lineWidth: 1)
                                    )
                                    .overlay {
                                        Text("\(index + 1)")
                                            .font(.title3.weight(.semibold))
                                            .foregroundStyle(note.paperColor.isDark ? .white.opacity(0.7) : .secondary)
                                    }
                                    .shadow(color: .black.opacity(0.06), radius: 3, x: 0, y: 1)

                                Text("Trang \(index + 1)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .padding(.vertical, 12)
            }
        }
        .frame(width: 148)
        .background(Color(.systemBackground))
        .overlay(alignment: .leading) {
            Divider()
        }
    }

    // MARK: - Split View Note Picker

    private func splitNotePickerSheet(currentNoteId: UUID) -> some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        let created = store.createNote(subjectId: nil, template: .lined, paperColor: .white)
                        secondaryNoteId = created.id
                        showSplitNotePicker = false
                    } label: {
                        Label("Tạo trang giấy Take Note mới bên cạnh", systemImage: "plus.rectangle.on.rectangle")
                            .font(.headline)
                            .foregroundStyle(.blue)
                    }
                }

                Section("Chọn tài liệu mở song song (PDF / Ghi chú)") {
                    ForEach(store.notes.filter { $0.id != currentNoteId }) { item in
                        Button {
                            secondaryNoteId = item.id
                            showSplitNotePicker = false
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: item.hasPDF ? "doc.richtext.fill" : item.template.systemImage)
                                    .foregroundStyle(item.hasPDF ? .red : .blue)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                        .font(.headline)
                                        .foregroundStyle(.primary)
                                    Text("\(item.pageCount) trang • \(item.template.displayName)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if secondaryNoteId == item.id {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(.blue)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Mở song song 2 tài liệu")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { showSplitNotePicker = false }
                }
            }
        }
    }

    // MARK: - Helpers

    private func handleStrokeEnded() {
        guard autoReturnFromEraser,
              (toolMode == .eraserObject || toolMode == .eraserPixel) else { return }
        let target = (previousToolMode == .highlighter) ? EditorToolMode.highlighter : EditorToolMode.pen
        toolMode = target
    }

    private func handlePencilDoubleTap() {
        let feedbackMessage: String
        if toolMode == .eraserObject || toolMode == .eraserPixel {
            toolMode = previousToolMode
            feedbackMessage = (toolMode == .highlighter) ? "Quay lại Dạ quang" : "Quay lại \(penStyle.displayName)"
        } else {
            if toolMode == .pen || toolMode == .highlighter {
                previousToolMode = toolMode
            }
            toolMode = .eraserObject
            feedbackMessage = "Đã chuyển sang Tẩy"
        }

        withAnimation(.easeInOut(duration: 0.18)) {
            pencilGestureToast = feedbackMessage
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            if pencilGestureToast == feedbackMessage {
                withAnimation(.easeOut(duration: 0.2)) {
                    pencilGestureToast = nil
                }
            }
        }
    }

    private func handlePencilSqueeze(at location: CGPoint, in size: CGSize) {
        squeezeAnchorPoint = location
        withAnimation(.spring(response: 0.25, dampingFraction: 0.82)) {
            showSqueezePalette.toggle()
        }
    }

    private func addTextBox(at point: CGPoint, note: NoteItem) {
        let colorHex = note.paperColor.isDark ? "#FFFFFF" : "#1C1C1E"
        let newBox = NoteTextBox(
            text: "Nhập văn bản...",
            x: Double(max(30, point.x - 100)),
            y: Double(max(30, point.y - 24)),
            width: 260,
            fontSize: 20,
            colorHex: colorHex
        )
        overlays.textBoxes.append(newBox)
        store.saveOverlays(overlays, for: note.id)
    }

    private func exportPDF(for note: NoteItem) {
        let drawings = canvasController.currentPageDrawings()
        for (pageIndex, drawing) in drawings {
            store.savePageDrawing(drawing, pageIndex: pageIndex, for: note.id, updateTimestamp: false)
        }
        do {
            let url = try PDFExporter.exportNoteToPDF(
                title: note.title,
                pageDrawings: drawings,
                overlays: overlays,
                template: note.template,
                paperColor: note.paperColor,
                pageCount: note.pageCount,
                sourcePDFURL: note.hasPDF ? store.pdfURL(for: note.id) : nil,
                loadImage: { filename in store.loadInsertedImage(filename: filename, for: note.id) }
            )
            exportedPDFURL = url
            showShareSheet = true
        } catch {
            exportErrorMessage = error.localizedDescription
        }
    }
}
