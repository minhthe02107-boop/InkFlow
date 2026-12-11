import PDFKit
import PencilKit
import SwiftUI
import UIKit

@MainActor
final class NoteCanvasController: ObservableObject {
    weak var viewController: NoteCanvasViewController?

    @Published var canUndo: Bool = false
    @Published var canRedo: Bool = false
    @Published var isSystemToolPickerVisible: Bool = false

    func undo() {
        viewController?.performUndo()
    }

    func redo() {
        viewController?.performRedo()
    }

    func clearDrawing() {
        viewController?.clearDrawing()
    }

    func resetZoom() {
        viewController?.fitPageWidth(animated: true)
    }

    func scrollToPage(_ index: Int) {
        viewController?.scrollToPage(index: index)
    }

    func toggleSystemToolPicker() {
        isSystemToolPickerVisible.toggle()
        viewController?.setSystemToolPickerVisible(isSystemToolPickerVisible)
    }

    func visibleCenterPointInCanvas() -> CGPoint {
        viewController?.visibleCenterPointInCanvas() ?? CGPoint(x: 160, y: 200)
    }

    func currentPageDrawings() -> [Int: PKDrawing] {
        viewController?.exportPageDrawings() ?? [:]
    }
}

struct NoteCanvasRepresentable: UIViewControllerRepresentable {
    let noteId: UUID
    let template: PaperTemplate
    let paperColor: PaperColor
    let pageCount: Int
    let pdfURL: URL?
    let pencilOnly: Bool
    let toolMode: EditorToolMode
    let penStyle: PenStyle
    let penColorHex: String
    let penWidth: CGFloat
    let penOpacity: CGFloat
    let highlighterColorHex: String
    let highlighterWidth: CGFloat
    let highlighterOpacity: CGFloat
    let overlays: NoteOverlayData
    let loadPageDrawings: ([CGRect]) -> [Int: PKDrawing]
    let loadImage: (String) -> UIImage?
    let controller: NoteCanvasController
    let onPageDrawingChanged: (PKDrawing, Int) -> Void
    let onToolStrokeEnded: () -> Void
    let onOverlaysChanged: (NoteOverlayData) -> Void
    let onCanvasTappedForText: (CGPoint) -> Void
    let onImageCopied: (UIImage) -> Void
    let onRegionCaptured: (UIImage) -> Void
    let onPencilDoubleTap: () -> Void
    let onPencilSqueeze: (CGPoint) -> Void

    func makeUIViewController(context: Context) -> NoteCanvasViewController {
        let vc = NoteCanvasViewController()
        vc.onPageDrawingChanged = onPageDrawingChanged
        vc.onToolStrokeEnded = onToolStrokeEnded
        vc.onOverlaysChanged = onOverlaysChanged
        vc.onCanvasTappedForText = onCanvasTappedForText
        vc.onImageCopied = onImageCopied
        vc.onRegionCaptured = onRegionCaptured
        vc.onPencilDoubleTap = onPencilDoubleTap
        vc.onPencilSqueeze = onPencilSqueeze
        vc.loadPageDrawingsClosure = loadPageDrawings
        vc.loadImageClosure = loadImage
        vc.onUndoStateChanged = { [weak controller] canUndo, canRedo in
            Task { @MainActor in
                controller?.canUndo = canUndo
                controller?.canRedo = canRedo
            }
        }
        controller.viewController = vc
        vc.configure(
            noteId: noteId,
            template: template,
            paperColor: paperColor,
            pageCount: pageCount,
            pdfURL: pdfURL,
            pencilOnly: pencilOnly,
            toolMode: toolMode,
            penStyle: penStyle,
            penColorHex: penColorHex,
            penWidth: penWidth,
            penOpacity: penOpacity,
            highlighterColorHex: highlighterColorHex,
            highlighterWidth: highlighterWidth,
            highlighterOpacity: highlighterOpacity,
            overlays: overlays
        )
        return vc
    }

    func updateUIViewController(_ uiViewController: NoteCanvasViewController, context: Context) {
        controller.viewController = uiViewController
        uiViewController.onPageDrawingChanged = onPageDrawingChanged
        uiViewController.onToolStrokeEnded = onToolStrokeEnded
        uiViewController.onOverlaysChanged = onOverlaysChanged
        uiViewController.onCanvasTappedForText = onCanvasTappedForText
        uiViewController.onImageCopied = onImageCopied
        uiViewController.onRegionCaptured = onRegionCaptured
        uiViewController.onPencilDoubleTap = onPencilDoubleTap
        uiViewController.onPencilSqueeze = onPencilSqueeze
        uiViewController.loadPageDrawingsClosure = loadPageDrawings
        uiViewController.loadImageClosure = loadImage
        uiViewController.configure(
            noteId: noteId,
            template: template,
            paperColor: paperColor,
            pageCount: pageCount,
            pdfURL: pdfURL,
            pencilOnly: pencilOnly,
            toolMode: toolMode,
            penStyle: penStyle,
            penColorHex: penColorHex,
            penWidth: penWidth,
            penOpacity: penOpacity,
            highlighterColorHex: highlighterColorHex,
            highlighterWidth: highlighterWidth,
            highlighterOpacity: highlighterOpacity,
            overlays: overlays
        )
    }
}

final class NoteCanvasViewController: UIViewController, UIScrollViewDelegate, PKCanvasViewDelegate, UIPencilInteractionDelegate {
    private let scrollView = UIScrollView()
    private let containerView = UIView()
    private let pagesContainerView = UIView()
    private let canvasesContainerView = UIView()
    private let overlaysContainerView = UIView()
    private let toolPicker = PKToolPicker()
    private let snipOverlayView = SnipOverlayView()
    private let pdfPageCache = NSCache<NSString, UIImage>()
    private var textTapGesture: UITapGestureRecognizer?

    private var currentNoteId: UUID?
    private var currentTemplate: PaperTemplate = .lined
    private var currentPaperColor: PaperColor = .white
    private var currentPageCount: Int = 1
    private var currentPDFURL: URL?
    private var currentPDFDocument: PDFDocument?
    private var currentOverlays = NoteOverlayData()
    private var currentToolMode: EditorToolMode = .pen

    private var pageViews: [SinglePageView] = []
    private var pageCanvases: [PKCanvasView] = []
    private var pageDrawings: [Int: PKDrawing] = [:]
    private var pendingSaveWorkItems: [Int: DispatchWorkItem] = [:]

    private var undoPageStack: [Int] = []
    private var redoPageStack: [Int] = []
    private var isApplyingProgrammaticChange = false
    private var isUndoRedoInProgress = false
    private var hasPerformedInitialFit = false
    private var isSystemToolPickerShown = false

    var onPageDrawingChanged: ((PKDrawing, Int) -> Void)?
    var onToolStrokeEnded: (() -> Void)?
    var onOverlaysChanged: ((NoteOverlayData) -> Void)?
    var onCanvasTappedForText: ((CGPoint) -> Void)?
    var onImageCopied: ((UIImage) -> Void)?
    var onRegionCaptured: ((UIImage) -> Void)?
    var onPencilDoubleTap: (() -> Void)?
    var onPencilSqueeze: ((CGPoint) -> Void)?
    var onUndoStateChanged: ((Bool, Bool) -> Void)?
    var loadPageDrawingsClosure: (([CGRect]) -> [Int: PKDrawing])?
    var loadImageClosure: ((String) -> UIImage?)?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor.systemGroupedBackground

        scrollView.delegate = self
        scrollView.minimumZoomScale = 0.4
        scrollView.maximumZoomScale = 4.0
        scrollView.bouncesZoom = true
        scrollView.alwaysBounceVertical = true
        scrollView.showsVerticalScrollIndicator = true
        scrollView.showsHorizontalScrollIndicator = true
        scrollView.backgroundColor = UIColor.systemGroupedBackground
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(scrollView)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        containerView.backgroundColor = .clear
        scrollView.addSubview(containerView)

        pagesContainerView.backgroundColor = .clear
        pagesContainerView.isUserInteractionEnabled = false
        containerView.addSubview(pagesContainerView)

        canvasesContainerView.backgroundColor = .clear
        containerView.addSubview(canvasesContainerView)

        overlaysContainerView.backgroundColor = .clear
        containerView.addSubview(overlaysContainerView)

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTextPlacementTap(_:)))
        tap.cancelsTouchesInView = false
        tap.isEnabled = false
        containerView.addGestureRecognizer(tap)
        textTapGesture = tap

        snipOverlayView.isHidden = true
        snipOverlayView.translatesAutoresizingMaskIntoConstraints = false
        snipOverlayView.onSelectionCompleted = { [weak self] overlayRect in
            self?.captureRegion(fromOverlayRect: overlayRect)
        }
        view.addSubview(snipOverlayView)

        pdfPageCache.countLimit = 40
        pdfPageCache.totalCostLimit = 110 * 1024 * 1024

        let pencilInteraction = UIPencilInteraction()
        pencilInteraction.delegate = self
        view.addInteraction(pencilInteraction)

        NSLayoutConstraint.activate([
            snipOverlayView.topAnchor.constraint(equalTo: view.topAnchor),
            snipOverlayView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            snipOverlayView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            snipOverlayView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        for canvas in pageCanvases {
            toolPicker.addObserver(canvas)
        }
        setSystemToolPickerVisible(isSystemToolPickerShown)
        if !hasPerformedInitialFit {
            hasPerformedInitialFit = true
            fitPageWidth(animated: false)
        }
        notifyUndoState()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        flushAllPendingSaves()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        centerContentIfNeeded()
    }

    func setSystemToolPickerVisible(_ visible: Bool) {
        isSystemToolPickerShown = visible
        if let activeCanvas = pageCanvases.first {
            toolPicker.setVisible(visible, forFirstResponder: activeCanvas)
            if visible {
                activeCanvas.becomeFirstResponder()
            } else {
                activeCanvas.resignFirstResponder()
            }
        }
    }

    func configure(
        noteId: UUID,
        template: PaperTemplate,
        paperColor: PaperColor,
        pageCount: Int,
        pdfURL: URL?,
        pencilOnly: Bool,
        toolMode: EditorToolMode,
        penStyle: PenStyle,
        penColorHex: String,
        penWidth: CGFloat,
        penOpacity: CGFloat,
        highlighterColorHex: String,
        highlighterWidth: CGFloat,
        highlighterOpacity: CGFloat,
        overlays: NoteOverlayData
    ) {
        let isSwitchingNote = (currentNoteId != noteId)
        if isSwitchingNote {
            flushAllPendingSaves()
            currentNoteId = noteId
            hasPerformedInitialFit = false
            pdfPageCache.removeAllObjects()
            undoPageStack.removeAll()
            redoPageStack.removeAll()
        }

        let pdfChanged = (currentPDFURL != pdfURL) || isSwitchingNote
        if pdfChanged {
            currentPDFURL = pdfURL
            currentPDFDocument = pdfURL.flatMap { PDFDocument(url: $0) }
        }

        let layoutNeedsRebuild = isSwitchingNote
            || pdfChanged
            || currentPageCount != pageCount
            || currentTemplate != template
            || currentPaperColor != paperColor

        currentTemplate = template
        currentPaperColor = paperColor
        currentPageCount = max(1, pageCount)

        if layoutNeedsRebuild {
            rebuildPages(reloadDrawings: isSwitchingNote)
            if isSwitchingNote, view.window != nil {
                fitPageWidth(animated: false)
                hasPerformedInitialFit = true
            }
            notifyUndoState()
        }

        if currentOverlays != overlays || isSwitchingNote {
            currentOverlays = overlays
            rebuildOverlayViews()
        }

        currentToolMode = toolMode
        applyToolAndInputPolicy(
            toolMode: toolMode,
            penStyle: penStyle,
            pencilOnly: pencilOnly,
            penColorHex: penColorHex,
            penWidth: penWidth,
            penOpacity: penOpacity,
            highlighterColorHex: highlighterColorHex,
            highlighterWidth: highlighterWidth,
            highlighterOpacity: highlighterOpacity
        )

        let isSnip = (toolMode == .snipAI || toolMode == .copyImage)
        snipOverlayView.isHidden = !isSnip
        if isSnip {
            snipOverlayView.configureStyle(isAI: toolMode == .snipAI)
            snipOverlayView.resetSelection()
        }
    }

    private func makePenTool(style: PenStyle, color: UIColor, width: CGFloat) -> PKInkingTool {
        switch style {
        case .ballpoint:
            return PKInkingTool(.pen, color: color, width: width)
        case .pencil:
            return PKInkingTool(.pencil, color: color, width: width)
        case .fountain:
            if #available(iOS 17.0, *) {
                return PKInkingTool(.fountainPen, color: color, width: width)
            }
            return PKInkingTool(.pen, color: color, width: width)
        case .monoline:
            if #available(iOS 17.0, *) {
                return PKInkingTool(.monoline, color: color, width: width)
            }
            return PKInkingTool(.pen, color: color, width: width)
        }
    }

    private func applyToolAndInputPolicy(
        toolMode: EditorToolMode,
        penStyle: PenStyle,
        pencilOnly: Bool,
        penColorHex: String,
        penWidth: CGFloat,
        penOpacity: CGFloat,
        highlighterColorHex: String,
        highlighterWidth: CGFloat,
        highlighterOpacity: CGFloat
    ) {
        let activeTool: PKTool?
        let isDrawingTool: Bool

        switch toolMode {
        case .pen:
            isDrawingTool = true
            let inkColor = UIColor(hex: penColorHex).withAlphaComponent(max(0.15, min(1.0, penOpacity)))
            activeTool = makePenTool(style: penStyle, color: inkColor, width: penWidth)
        case .highlighter:
            isDrawingTool = true
            activeTool = PKInkingTool(
                .marker,
                color: UIColor(hex: highlighterColorHex).withAlphaComponent(max(0.15, min(0.85, highlighterOpacity))),
                width: highlighterWidth
            )
        case .eraserObject:
            isDrawingTool = true
            activeTool = PKEraserTool(.vector)
        case .eraserPixel:
            isDrawingTool = true
            activeTool = PKEraserTool(.bitmap)
        case .lasso:
            isDrawingTool = true
            activeTool = PKLassoTool()
        case .hand, .text, .copyImage, .snipAI:
            isDrawingTool = false
            activeTool = nil
        }

        canvasesContainerView.isUserInteractionEnabled = isDrawingTool
        for canvas in pageCanvases {
            canvas.isUserInteractionEnabled = isDrawingTool
            canvas.drawingPolicy = pencilOnly ? .pencilOnly : .anyInput
            if !isSystemToolPickerShown, let tool = activeTool {
                canvas.tool = tool
            }
        }

        overlaysContainerView.isUserInteractionEnabled = (toolMode == .hand || toolMode == .text)
        textTapGesture?.isEnabled = (toolMode == .text)

        if !isDrawingTool {
            scrollView.panGestureRecognizer.minimumNumberOfTouches = 1
            scrollView.panGestureRecognizer.allowedTouchTypes = [
                NSNumber(value: UITouch.TouchType.direct.rawValue),
                NSNumber(value: UITouch.TouchType.pencil.rawValue)
            ]
        } else if pencilOnly {
            scrollView.panGestureRecognizer.minimumNumberOfTouches = 1
            scrollView.panGestureRecognizer.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        } else {
            scrollView.panGestureRecognizer.minimumNumberOfTouches = 2
            scrollView.panGestureRecognizer.allowedTouchTypes = [
                NSNumber(value: UITouch.TouchType.direct.rawValue),
                NSNumber(value: UITouch.TouchType.pencil.rawValue)
            ]
        }
    }

    private func rebuildPages(reloadDrawings: Bool) {
        let layout = PageLayoutMetrics.computePageFrames(
            pageCount: currentPageCount,
            pdfDocument: currentPDFDocument
        )

        if reloadDrawings {
            pageDrawings = loadPageDrawingsClosure?(layout.frames) ?? [:]
        }

        pageViews.forEach { $0.removeFromSuperview() }
        pageViews.removeAll()

        pageCanvases.forEach {
            toolPicker.removeObserver($0)
            $0.removeFromSuperview()
        }
        pageCanvases.removeAll()

        isApplyingProgrammaticChange = true
        defer { isApplyingProgrammaticChange = false }

        for (index, frame) in layout.frames.enumerated() {
            let pageView = SinglePageView(frame: frame)
            pageView.template = currentTemplate
            pageView.paperColor = currentPaperColor
            pageView.pdfPage = currentPDFDocument?.page(at: index)
            pageView.pageNumber = index + 1
            pagesContainerView.addSubview(pageView)
            pageViews.append(pageView)

            // Individual per-page PKCanvasView keeps PencilKit fast and flash-free even on 200+ page PDFs
            let pageCanvas = PKCanvasView(frame: frame)
            pageCanvas.tag = index
            pageCanvas.delegate = self
            pageCanvas.isScrollEnabled = false
            pageCanvas.backgroundColor = .clear
            pageCanvas.isOpaque = false
            pageCanvas.drawing = pageDrawings[index] ?? PKDrawing()
            pageCanvas.undoManager?.removeAllActions()
            canvasesContainerView.addSubview(pageCanvas)
            toolPicker.addObserver(pageCanvas)
            pageCanvases.append(pageCanvas)
        }

        let totalSize = layout.totalSize
        containerView.frame = CGRect(origin: .zero, size: totalSize)
        pagesContainerView.frame = containerView.bounds
        canvasesContainerView.frame = containerView.bounds
        overlaysContainerView.frame = containerView.bounds
        scrollView.contentSize = CGSize(
            width: totalSize.width * scrollView.zoomScale,
            height: totalSize.height * scrollView.zoomScale
        )
        centerContentIfNeeded()
        renderVisiblePDFPages(forZoomScale: scrollView.zoomScale, highQuality: true)
    }

    private func currentVisibleCanvasRect(paddingPages: CGFloat = 0.75) -> CGRect {
        let safeScale = max(0.2, scrollView.zoomScale)
        let pad = PageLayoutMetrics.defaultPageHeight * paddingPages
        return CGRect(
            x: scrollView.contentOffset.x / safeScale,
            y: (scrollView.contentOffset.y / safeScale) - pad,
            width: scrollView.bounds.width / safeScale,
            height: (scrollView.bounds.height / safeScale) + pad * 2.0
        )
    }

    private func renderVisiblePDFPages(forZoomScale zoomScale: CGFloat, highQuality: Bool) {
        guard currentPDFDocument != nil, let docKey = currentNoteId?.uuidString else { return }
        let visibleInCanvas = currentVisibleCanvasRect()
        let baseScale = zoomScale * UIScreen.main.scale
        let targetRenderScale = highQuality
            ? min(2.5, max(1.5, baseScale))
            : min(1.5, max(1.0, baseScale))

        for pageView in pageViews where pageView.pdfPage != nil {
            let pageFrame = pageView.frame
            if pageFrame.intersects(visibleInCanvas) || pageViews.count <= 3 {
                pageView.renderPDFIfNeeded(
                    targetScale: targetRenderScale,
                    cache: pdfPageCache,
                    docKey: docKey,
                    isStillVisible: { [weak self] in
                        var stillNear = true
                        DispatchQueue.main.sync {
                            guard let self else { stillNear = false; return }
                            stillNear = pageFrame.intersects(self.currentVisibleCanvasRect(paddingPages: 1.2))
                        }
                        return stillNear
                    }
                )
            }
        }
    }

    private func rebuildOverlayViews() {
        overlaysContainerView.subviews.forEach { $0.removeFromSuperview() }

        for imgItem in currentOverlays.images {
            guard let uiImage = loadImageClosure?(imgItem.filename) else { continue }
            let view = DraggableImageOverlayView(item: imgItem, image: uiImage)
            view.onUpdated = { [weak self] updated in
                guard let self else { return }
                if let idx = self.currentOverlays.images.firstIndex(where: { $0.id == updated.id }) {
                    self.currentOverlays.images[idx] = updated
                    self.onOverlaysChanged?(self.currentOverlays)
                }
            }
            view.onDelete = { [weak self] id in
                guard let self else { return }
                self.currentOverlays.images.removeAll { $0.id == id }
                self.rebuildOverlayViews()
                self.onOverlaysChanged?(self.currentOverlays)
            }
            overlaysContainerView.addSubview(view)
        }

        for box in currentOverlays.textBoxes {
            let view = DraggableTextBoxOverlayView(box: box)
            view.onUpdated = { [weak self] updated in
                guard let self else { return }
                if let idx = self.currentOverlays.textBoxes.firstIndex(where: { $0.id == updated.id }) {
                    self.currentOverlays.textBoxes[idx] = updated
                    self.onOverlaysChanged?(self.currentOverlays)
                }
            }
            view.onDelete = { [weak self] id in
                guard let self else { return }
                self.currentOverlays.textBoxes.removeAll { $0.id == id }
                self.rebuildOverlayViews()
                self.onOverlaysChanged?(self.currentOverlays)
            }
            overlaysContainerView.addSubview(view)
        }
    }

    @objc private func handleTextPlacementTap(_ gesture: UITapGestureRecognizer) {
        let point = gesture.location(in: containerView)
        for subview in overlaysContainerView.subviews where subview.frame.contains(point) {
            return
        }
        onCanvasTappedForText?(point)
    }

    func visibleCenterPointInCanvas() -> CGPoint {
        let visibleCenter = CGPoint(
            x: scrollView.contentOffset.x + scrollView.bounds.width / 2,
            y: scrollView.contentOffset.y + scrollView.bounds.height / 2
        )
        let scale = max(0.1, scrollView.zoomScale)
        return CGPoint(
            x: max(40, min(PageLayoutMetrics.pageWidth - 200, visibleCenter.x / scale - 130)),
            y: max(60, visibleCenter.y / scale - 100)
        )
    }

    func scrollToPage(index: Int) {
        guard index >= 0, index < pageViews.count else { return }
        let pageFrame = pageViews[index].frame
        let targetY = max(0, pageFrame.minY * scrollView.zoomScale - 16)
        scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: targetY), animated: true)
    }

    func fitPageWidth(animated: Bool) {
        let availableWidth = scrollView.bounds.width
        guard availableWidth > 0, containerView.bounds.width > 0 else { return }
        let targetScale = min(1.25, max(scrollView.minimumZoomScale, availableWidth / containerView.bounds.width))
        scrollView.setZoomScale(targetScale, animated: animated)
        centerContentIfNeeded()
    }

    private func centerContentIfNeeded() {
        let boundsSize = scrollView.bounds.size
        let contentSize = scrollView.contentSize
        let horizontalInset = max(0, (boundsSize.width - contentSize.width) / 2.0)
        let verticalInset = max(0, (boundsSize.height - contentSize.height) / 2.0)
        scrollView.contentInset = UIEdgeInsets(
            top: verticalInset,
            left: horizontalInset,
            bottom: max(140, verticalInset),
            right: horizontalInset
        )
    }

    func exportPageDrawings() -> [Int: PKDrawing] {
        pageDrawings
    }

    private func captureRegion(fromOverlayRect overlayRect: CGRect) {
        let rawCanvasRect = containerView.convert(overlayRect, from: snipOverlayView)
        let clampedRect = rawCanvasRect.intersection(containerView.bounds)
        guard clampedRect.width >= 16, clampedRect.height >= 16 else { return }

        let format = UIGraphicsImageRendererFormat()
        format.scale = 2.0
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(size: clampedRect.size, format: format)
        let image = renderer.image { rendererContext in
            let ctx = rendererContext.cgContext
            ctx.setFillColor(currentPaperColor.uiColor.cgColor)
            ctx.fill(CGRect(origin: .zero, size: clampedRect.size))

            ctx.saveGState()
            ctx.translateBy(x: -clampedRect.minX, y: -clampedRect.minY)
            for pageView in pageViews where pageView.frame.intersects(clampedRect) {
                ctx.saveGState()
                ctx.translateBy(x: pageView.frame.minX, y: pageView.frame.minY)
                let localBounds = CGRect(origin: .zero, size: pageView.frame.size)
                if let pdfPage = pageView.pdfPage {
                    PageLayoutMetrics.drawPDFPage(pdfPage, in: localBounds, context: ctx)
                } else {
                    PageLayoutMetrics.drawPaperPattern(
                        pageView.template,
                        paperColor: pageView.paperColor,
                        in: localBounds,
                        context: ctx
                    )
                }
                ctx.restoreGState()
            }
            ctx.restoreGState()

            PageLayoutMetrics.drawOverlays(
                currentOverlays,
                inCanvasRect: clampedRect,
                targetRect: CGRect(origin: .zero, size: clampedRect.size),
                loadImage: { [weak self] name in self?.loadImageClosure?(name) }
            )

            // Composite per-page ink strokes intersecting the snipped rectangle
            for (index, pageView) in pageViews.enumerated() {
                let intersection = pageView.frame.intersection(clampedRect)
                guard !intersection.isNull,
                      let drawing = pageDrawings[index],
                      !drawing.strokes.isEmpty else { continue }
                let localRect = intersection.offsetBy(dx: -pageView.frame.minX, dy: -pageView.frame.minY)
                let targetRect = intersection.offsetBy(dx: -clampedRect.minX, dy: -clampedRect.minY)
                let inkImage = drawing.image(from: localRect, scale: 2.0)
                inkImage.draw(in: targetRect)
            }
        }

        UIPasteboard.general.image = image
        if currentToolMode == .copyImage {
            onImageCopied?(image)
        } else {
            onRegionCaptured?(image)
        }
    }

    // MARK: - Per-Page Undo / Redo & Persistence

    func performUndo() {
        guard let pageIndex = undoPageStack.popLast(),
              pageIndex >= 0,
              pageIndex < pageCanvases.count else { return }
        let canvas = pageCanvases[pageIndex]
        isUndoRedoInProgress = true
        canvas.undoManager?.undo()
        isUndoRedoInProgress = false
        redoPageStack.append(pageIndex)
        pageDrawings[pageIndex] = canvas.drawing
        notifyUndoState()
        scheduleSave(forPage: pageIndex)
    }

    func performRedo() {
        guard let pageIndex = redoPageStack.popLast(),
              pageIndex >= 0,
              pageIndex < pageCanvases.count else { return }
        let canvas = pageCanvases[pageIndex]
        isUndoRedoInProgress = true
        canvas.undoManager?.redo()
        isUndoRedoInProgress = false
        undoPageStack.append(pageIndex)
        pageDrawings[pageIndex] = canvas.drawing
        notifyUndoState()
        scheduleSave(forPage: pageIndex)
    }

    func clearDrawing() {
        isApplyingProgrammaticChange = true
        for (index, canvas) in pageCanvases.enumerated() {
            canvas.drawing = PKDrawing()
            canvas.undoManager?.removeAllActions()
            pageDrawings[index] = PKDrawing()
            onPageDrawingChanged?(PKDrawing(), index)
        }
        isApplyingProgrammaticChange = false
        undoPageStack.removeAll()
        redoPageStack.removeAll()
        notifyUndoState()
    }

    private func notifyUndoState() {
        onUndoStateChanged?(!undoPageStack.isEmpty, !redoPageStack.isEmpty)
    }

    private func scheduleSave(forPage pageIndex: Int) {
        pendingSaveWorkItems[pageIndex]?.cancel()
        let drawingSnapshot = pageDrawings[pageIndex] ?? PKDrawing()
        let work = DispatchWorkItem { [weak self] in
            self?.onPageDrawingChanged?(drawingSnapshot, pageIndex)
        }
        pendingSaveWorkItems[pageIndex] = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    private func flushAllPendingSaves() {
        for (pageIndex, workItem) in pendingSaveWorkItems {
            workItem.cancel()
            onPageDrawingChanged?(pageDrawings[pageIndex] ?? PKDrawing(), pageIndex)
        }
        pendingSaveWorkItems.removeAll()
    }

    // MARK: - UIScrollViewDelegate

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        containerView
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        renderVisiblePDFPages(forZoomScale: scrollView.zoomScale, highQuality: false)
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        renderVisiblePDFPages(forZoomScale: scrollView.zoomScale, highQuality: true)
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate {
            renderVisiblePDFPages(forZoomScale: scrollView.zoomScale, highQuality: true)
        }
    }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        centerContentIfNeeded()
    }

    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        renderVisiblePDFPages(forZoomScale: scale, highQuality: true)
    }

    // MARK: - UIPencilInteractionDelegate (Apple Pencil 2 & Apple Pencil Pro)

    func pencilInteractionDidTap(_ interaction: UIPencilInteraction) {
        DispatchQueue.main.async { [weak self] in
            self?.onPencilDoubleTap?()
        }
    }

    @available(iOS 17.5, *)
    func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveSqueeze squeeze: UIPencilInteraction.Squeeze) {
        guard squeeze.phase == .ended else { return }
        let location = squeeze.hoverPose?.location ?? CGPoint(x: view.bounds.midX, y: view.bounds.midY)
        DispatchQueue.main.async { [weak self] in
            self?.onPencilSqueeze?(location)
        }
    }

    // MARK: - PKCanvasViewDelegate

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        guard !isApplyingProgrammaticChange else { return }
        let pageIndex = canvasView.tag
        pageDrawings[pageIndex] = canvasView.drawing
        if !isUndoRedoInProgress {
            undoPageStack.append(pageIndex)
            redoPageStack.removeAll()
        }
        notifyUndoState()
        scheduleSave(forPage: pageIndex)
    }

    func canvasViewDidEndUsingTool(_ canvasView: PKCanvasView) {
        DispatchQueue.main.async { [weak self] in
            self?.onToolStrokeEnded?()
        }
    }
}

// MARK: - Draggable Text Box Overlay

final class DraggableTextBoxOverlayView: UIView, UITextViewDelegate {
    private var box: NoteTextBox
    private let textView = UITextView()
    private let deleteButton = UIButton(type: .system)

    var onUpdated: ((NoteTextBox) -> Void)?
    var onDelete: ((UUID) -> Void)?

    init(box: NoteTextBox) {
        self.box = box
        super.init(frame: CGRect(x: box.x, y: box.y, width: box.width, height: 110))
        backgroundColor = UIColor.systemBlue.withAlphaComponent(0.04)
        layer.cornerRadius = 8
        layer.borderWidth = 1
        layer.borderColor = UIColor.systemBlue.withAlphaComponent(0.35).cgColor

        textView.text = box.text
        textView.font = UIFont.systemFont(ofSize: CGFloat(box.fontSize))
        textView.textColor = UIColor(hex: box.colorHex)
        textView.backgroundColor = .clear
        textView.isScrollEnabled = false
        textView.delegate = self
        textView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(textView)

        deleteButton.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
        deleteButton.tintColor = .systemRed
        deleteButton.translatesAutoresizingMaskIntoConstraints = false
        deleteButton.addTarget(self, action: #selector(handleDelete), for: .touchUpInside)
        addSubview(deleteButton)

        NSLayoutConstraint.activate([
            textView.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            textView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            textView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -26),
            textView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),

            deleteButton.topAnchor.constraint(equalTo: topAnchor, constant: 2),
            deleteButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
            deleteButton.widthAnchor.constraint(equalToConstant: 24),
            deleteButton.heightAnchor.constraint(equalToConstant: 24)
        ])

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        addGestureRecognizer(pan)
        fitHeight()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func fitHeight() {
        let fitting = textView.sizeThatFits(CGSize(width: frame.width - 32, height: .greatestFiniteMagnitude))
        frame.size.height = max(56, fitting.height + 16)
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        guard let parent = superview else { return }
        let translation = gesture.translation(in: parent)
        center = CGPoint(x: center.x + translation.x, y: center.y + translation.y)
        gesture.setTranslation(.zero, in: parent)
        if gesture.state == .ended {
            box.x = Double(frame.minX)
            box.y = Double(frame.minY)
            onUpdated?(box)
        }
    }

    @objc private func handleDelete() {
        onDelete?(box.id)
    }

    func textViewDidChange(_ textView: UITextView) {
        box.text = textView.text
        fitHeight()
        onUpdated?(box)
    }
}

// MARK: - Draggable & Resizable Image Overlay

final class DraggableImageOverlayView: UIView {
    private var item: NoteImageItem
    private let imageView = UIImageView()
    private let deleteButton = UIButton(type: .system)

    var onUpdated: ((NoteImageItem) -> Void)?
    var onDelete: ((UUID) -> Void)?

    init(item: NoteImageItem, image: UIImage) {
        self.item = item
        super.init(frame: CGRect(x: item.x, y: item.y, width: item.width, height: item.height))
        layer.cornerRadius = 8
        layer.borderWidth = 1.2
        layer.borderColor = UIColor.systemBlue.withAlphaComponent(0.45).cgColor
        clipsToBounds = true

        imageView.image = image
        imageView.contentMode = .scaleAspectFit
        imageView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(imageView)

        deleteButton.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
        deleteButton.tintColor = .systemRed
        deleteButton.backgroundColor = UIColor.white.withAlphaComponent(0.85)
        deleteButton.layer.cornerRadius = 12
        deleteButton.translatesAutoresizingMaskIntoConstraints = false
        deleteButton.addTarget(self, action: #selector(handleDelete), for: .touchUpInside)
        addSubview(deleteButton)

        NSLayoutConstraint.activate([
            imageView.topAnchor.constraint(equalTo: topAnchor),
            imageView.leadingAnchor.constraint(equalTo: leadingAnchor),
            imageView.trailingAnchor.constraint(equalTo: trailingAnchor),
            imageView.bottomAnchor.constraint(equalTo: bottomAnchor),

            deleteButton.topAnchor.constraint(equalTo: topAnchor, constant: 6),
            deleteButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            deleteButton.widthAnchor.constraint(equalToConstant: 26),
            deleteButton.heightAnchor.constraint(equalToConstant: 26)
        ])

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        addGestureRecognizer(pan)
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        addGestureRecognizer(pinch)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        guard let parent = superview else { return }
        let translation = gesture.translation(in: parent)
        center = CGPoint(x: center.x + translation.x, y: center.y + translation.y)
        gesture.setTranslation(.zero, in: parent)
        if gesture.state == .ended {
            item.x = Double(frame.minX)
            item.y = Double(frame.minY)
            onUpdated?(item)
        }
    }

    @objc private func handlePinch(_ gesture: UIPinchGestureRecognizer) {
        let scale = gesture.scale
        let newW = max(80, min(720, frame.width * scale))
        let newH = max(60, min(900, frame.height * scale))
        let oldCenter = center
        frame.size = CGSize(width: newW, height: newH)
        center = oldCenter
        gesture.scale = 1.0
        if gesture.state == .ended {
            item.x = Double(frame.minX)
            item.y = Double(frame.minY)
            item.width = Double(frame.width)
            item.height = Double(frame.height)
            onUpdated?(item)
        }
    }

    @objc private func handleDelete() {
        onDelete?(item.id)
    }
}

// MARK: - AI Region Snip Overlay

final class SnipOverlayView: UIView {
    var onSelectionCompleted: ((CGRect) -> Void)?

    private var startPoint: CGPoint?
    private var currentRect: CGRect = .zero
    private var accentUIColor: UIColor = .systemPurple
    private let hintLabel: UILabel = {
        let label = UILabel()
        label.text = "  Kéo Apple Pencil hoặc ngón tay để khoanh vùng copy & hỏi AI  "
        label.font = .systemFont(ofSize: 14, weight: .semibold)
        label.textColor = .white
        label.backgroundColor = UIColor.systemPurple.withAlphaComponent(0.92)
        label.layer.cornerRadius = 16
        label.clipsToBounds = true
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

    func configureStyle(isAI: Bool) {
        if isAI {
            accentUIColor = .systemPurple
            hintLabel.text = "  Kéo Apple Pencil để khoanh vùng hỏi AI  "
            hintLabel.backgroundColor = UIColor.systemPurple.withAlphaComponent(0.92)
        } else {
            accentUIColor = .systemBlue
            hintLabel.text = "  Bút sao chép ảnh: kéo Apple Pencil khoanh vùng cần cắt & copy  "
            hintLabel.backgroundColor = UIColor.systemBlue.withAlphaComponent(0.92)
        }
        setNeedsDisplay()
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
        isMultipleTouchEnabled = false
        addSubview(hintLabel)
        NSLayoutConstraint.activate([
            hintLabel.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: 12),
            hintLabel.centerXAnchor.constraint(equalTo: centerXAnchor),
            hintLabel.heightAnchor.constraint(equalToConstant: 34)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func resetSelection() {
        startPoint = nil
        currentRect = .zero
        setNeedsDisplay()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let point = touches.first?.location(in: self) else { return }
        startPoint = point
        currentRect = CGRect(origin: point, size: .zero)
        setNeedsDisplay()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let start = startPoint, let point = touches.first?.location(in: self) else { return }
        currentRect = CGRect(
            x: min(start.x, point.x),
            y: min(start.y, point.y),
            width: abs(point.x - start.x),
            height: abs(point.y - start.y)
        )
        setNeedsDisplay()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        let finalRect = currentRect
        resetSelection()
        if finalRect.width >= 20, finalRect.height >= 20 {
            onSelectionCompleted?(finalRect)
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        resetSelection()
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.setFillColor(UIColor.black.withAlphaComponent(0.18).cgColor)
        ctx.fill(bounds)

        guard currentRect.width > 1, currentRect.height > 1 else { return }
        ctx.clear(currentRect)

        ctx.setStrokeColor(accentUIColor.cgColor)
        ctx.setLineWidth(2.2)
        ctx.setLineDash(phase: 0, lengths: [6, 4])
        ctx.stroke(currentRect)
    }
}
