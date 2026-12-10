import PDFKit
import PencilKit
import SwiftUI
import UIKit

@MainActor
final class NoteCanvasController: ObservableObject {
    weak var viewController: NoteCanvasViewController?

    @Published var canUndo: Bool = false
    @Published var canRedo: Bool = false
    @Published var isToolPickerVisible: Bool = true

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

    func toggleToolPicker() {
        isToolPickerVisible.toggle()
        viewController?.setToolPickerVisible(isToolPickerVisible)
    }

    func currentDrawing() -> PKDrawing {
        viewController?.canvasView.drawing ?? PKDrawing()
    }
}

struct NoteCanvasRepresentable: UIViewControllerRepresentable {
    let noteId: UUID
    let template: PaperTemplate
    let pageCount: Int
    let pdfURL: URL?
    let pencilOnly: Bool
    let isSnipMode: Bool
    let loadDrawing: () -> PKDrawing
    let controller: NoteCanvasController
    let onDrawingChanged: (PKDrawing) -> Void
    let onRegionCaptured: (UIImage) -> Void

    func makeUIViewController(context: Context) -> NoteCanvasViewController {
        let vc = NoteCanvasViewController()
        vc.onDrawingChanged = onDrawingChanged
        vc.onRegionCaptured = onRegionCaptured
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
            pageCount: pageCount,
            pdfURL: pdfURL,
            pencilOnly: pencilOnly,
            isSnipMode: isSnipMode,
            loadDrawing: loadDrawing
        )
        return vc
    }

    func updateUIViewController(_ uiViewController: NoteCanvasViewController, context: Context) {
        controller.viewController = uiViewController
        uiViewController.onDrawingChanged = onDrawingChanged
        uiViewController.onRegionCaptured = onRegionCaptured
        uiViewController.configure(
            noteId: noteId,
            template: template,
            pageCount: pageCount,
            pdfURL: pdfURL,
            pencilOnly: pencilOnly,
            isSnipMode: isSnipMode,
            loadDrawing: loadDrawing
        )
    }
}

final class NoteCanvasViewController: UIViewController, UIScrollViewDelegate, PKCanvasViewDelegate {
    private let scrollView = UIScrollView()
    private let containerView = UIView()
    private let pagesContainerView = UIView()
    let canvasView = PKCanvasView()
    private let toolPicker = PKToolPicker()
    private let snipOverlayView = SnipOverlayView()

    private var currentNoteId: UUID?
    private var currentTemplate: PaperTemplate = .lined
    private var currentPageCount: Int = 1
    private var currentPDFURL: URL?
    private var currentPDFDocument: PDFDocument?
    private var pageViews: [SinglePageView] = []
    private var saveWorkItem: DispatchWorkItem?
    private var hasPerformedInitialFit = false
    private var isToolPickerShown = true

    var onDrawingChanged: ((PKDrawing) -> Void)?
    var onRegionCaptured: ((UIImage) -> Void)?
    var onUndoStateChanged: ((Bool, Bool) -> Void)?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .secondarySystemBackground

        scrollView.delegate = self
        scrollView.minimumZoomScale = 0.4
        scrollView.maximumZoomScale = 4.0
        scrollView.bouncesZoom = true
        scrollView.alwaysBounceVertical = true
        scrollView.showsVerticalScrollIndicator = true
        scrollView.showsHorizontalScrollIndicator = true
        scrollView.backgroundColor = .secondarySystemBackground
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

        canvasView.delegate = self
        canvasView.isScrollEnabled = false
        canvasView.backgroundColor = .clear
        canvasView.isOpaque = false
        canvasView.drawingPolicy = .pencilOnly
        containerView.addSubview(canvasView)

        snipOverlayView.isHidden = true
        snipOverlayView.translatesAutoresizingMaskIntoConstraints = false
        snipOverlayView.onSelectionCompleted = { [weak self] overlayRect in
            self?.captureRegion(fromOverlayRect: overlayRect)
        }
        view.addSubview(snipOverlayView)

        NSLayoutConstraint.activate([
            snipOverlayView.topAnchor.constraint(equalTo: view.topAnchor),
            snipOverlayView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            snipOverlayView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            snipOverlayView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        setupToolPicker()
        if !hasPerformedInitialFit {
            hasPerformedInitialFit = true
            fitPageWidth(animated: false)
        }
        notifyUndoState()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        flushPendingSave()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        centerContentIfNeeded()
    }

    private func setupToolPicker() {
        toolPicker.addObserver(canvasView)
        toolPicker.setVisible(isToolPickerShown, forFirstResponder: canvasView)
        if isToolPickerShown {
            canvasView.becomeFirstResponder()
        }
    }

    func setToolPickerVisible(_ visible: Bool) {
        isToolPickerShown = visible
        toolPicker.setVisible(visible, forFirstResponder: canvasView)
        if visible {
            canvasView.becomeFirstResponder()
        } else {
            canvasView.resignFirstResponder()
        }
    }

    func configure(
        noteId: UUID,
        template: PaperTemplate,
        pageCount: Int,
        pdfURL: URL?,
        pencilOnly: Bool,
        isSnipMode: Bool,
        loadDrawing: () -> PKDrawing
    ) {
        let isSwitchingNote = (currentNoteId != noteId)
        if isSwitchingNote {
            flushPendingSave()
            currentNoteId = noteId
            hasPerformedInitialFit = false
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

        currentTemplate = template
        currentPageCount = max(1, pageCount)

        if layoutNeedsRebuild {
            rebuildPages()
        }

        if isSwitchingNote {
            canvasView.drawing = loadDrawing()
            canvasView.undoManager?.removeAllActions()
            if view.window != nil {
                fitPageWidth(animated: false)
                hasPerformedInitialFit = true
            }
            notifyUndoState()
        }

        applyInputPolicy(pencilOnly: pencilOnly)
        snipOverlayView.isHidden = !isSnipMode
        if isSnipMode {
            snipOverlayView.resetSelection()
        }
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
            ctx.setFillColor(UIColor.white.cgColor)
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
                    PageLayoutMetrics.drawPaperPattern(pageView.template, in: localBounds, context: ctx)
                }
                ctx.restoreGState()
            }
            ctx.restoreGState()

            let inkImage = canvasView.drawing.image(from: clampedRect, scale: 2.0)
            inkImage.draw(in: CGRect(origin: .zero, size: clampedRect.size))
        }

        UIPasteboard.general.image = image
        onRegionCaptured?(image)
    }

    private func applyInputPolicy(pencilOnly: Bool) {
        canvasView.drawingPolicy = pencilOnly ? .pencilOnly : .anyInput
        if pencilOnly {
            // Finger pans smoothly while Apple Pencil exclusively draws
            scrollView.panGestureRecognizer.minimumNumberOfTouches = 1
            scrollView.panGestureRecognizer.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        } else {
            // Single finger draws; two fingers pan/zoom
            scrollView.panGestureRecognizer.minimumNumberOfTouches = 2
            scrollView.panGestureRecognizer.allowedTouchTypes = [
                NSNumber(value: UITouch.TouchType.direct.rawValue),
                NSNumber(value: UITouch.TouchType.pencil.rawValue)
            ]
        }
    }

    private func rebuildPages() {
        let layout = PageLayoutMetrics.computePageFrames(
            pageCount: currentPageCount,
            pdfDocument: currentPDFDocument
        )

        pageViews.forEach { $0.removeFromSuperview() }
        pageViews.removeAll()

        for (index, frame) in layout.frames.enumerated() {
            let pageView = SinglePageView(frame: frame)
            pageView.template = currentTemplate
            pageView.pdfPage = currentPDFDocument?.page(at: index)
            pageView.pageNumber = index + 1
            pagesContainerView.addSubview(pageView)
            pageViews.append(pageView)
        }

        let totalSize = layout.totalSize
        containerView.frame = CGRect(origin: .zero, size: totalSize)
        pagesContainerView.frame = containerView.bounds
        canvasView.frame = containerView.bounds
        scrollView.contentSize = CGSize(
            width: totalSize.width * scrollView.zoomScale,
            height: totalSize.height * scrollView.zoomScale
        )
        centerContentIfNeeded()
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
            bottom: max(120, verticalInset),
            right: horizontalInset
        )
    }

    // MARK: - Actions

    func performUndo() {
        canvasView.undoManager?.undo()
        notifyUndoState()
        scheduleSave()
    }

    func performRedo() {
        canvasView.undoManager?.redo()
        notifyUndoState()
        scheduleSave()
    }

    func clearDrawing() {
        canvasView.drawing = PKDrawing()
        notifyUndoState()
        scheduleSave()
    }

    private func notifyUndoState() {
        let canUndo = canvasView.undoManager?.canUndo ?? false
        let canRedo = canvasView.undoManager?.canRedo ?? false
        onUndoStateChanged?(canUndo, canRedo)
    }

    private func scheduleSave() {
        saveWorkItem?.cancel()
        let drawingSnapshot = canvasView.drawing
        let work = DispatchWorkItem { [weak self] in
            self?.onDrawingChanged?(drawingSnapshot)
        }
        saveWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    private func flushPendingSave() {
        guard saveWorkItem != nil else { return }
        saveWorkItem?.cancel()
        saveWorkItem = nil
        onDrawingChanged?(canvasView.drawing)
    }

    // MARK: - UIScrollViewDelegate

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        containerView
    }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        centerContentIfNeeded()
    }

    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        let screenScale = UIScreen.main.scale
        let targetScale = min(4.0, max(1.0, scale)) * screenScale
        for pageView in pageViews {
            pageView.contentScaleFactor = targetScale
        }
    }

    // MARK: - PKCanvasViewDelegate

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        notifyUndoState()
        scheduleSave()
    }
}

final class SnipOverlayView: UIView {
    var onSelectionCompleted: ((CGRect) -> Void)?

    private var startPoint: CGPoint?
    private var currentRect: CGRect = .zero
    private let hintLabel: UILabel = {
        let label = UILabel()
        label.text = "  Kéo Apple Pencil hoặc ngón tay để khoanh vùng copy & hỏi AI  "
        label.font = .systemFont(ofSize: 14, weight: .semibold)
        label.textColor = .white
        label.backgroundColor = UIColor.systemBlue.withAlphaComponent(0.92)
        label.layer.cornerRadius = 16
        label.clipsToBounds = true
        label.textAlignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        return label
    }()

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

        ctx.setStrokeColor(UIColor.systemBlue.cgColor)
        ctx.setLineWidth(2.2)
        ctx.setLineDash(phase: 0, lengths: [6, 4])
        ctx.stroke(currentRect)
    }
}
