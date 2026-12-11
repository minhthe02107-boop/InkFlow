import Foundation
import PDFKit
import PencilKit
import UIKit

enum PageLayoutMetrics {
    static let pageWidth: CGFloat = 794
    static let defaultPageHeight: CGFloat = 1123
    static let pageSpacing: CGFloat = 24
    static let margin: CGFloat = 24

    static func computePageFrames(pageCount: Int, pdfDocument: PDFDocument?) -> (frames: [CGRect], totalSize: CGSize) {
        let count = max(1, max(pageCount, pdfDocument?.pageCount ?? 0))
        var frames: [CGRect] = []
        var currentY: CGFloat = margin

        for index in 0..<count {
            let height: CGFloat
            if let pdfPage = pdfDocument?.page(at: index) {
                let rawBox = pdfPage.bounds(for: .mediaBox)
                let rotation = ((pdfPage.rotation % 360) + 360) % 360
                let effectiveSize: CGSize
                if rotation == 90 || rotation == 270 {
                    effectiveSize = CGSize(width: rawBox.height, height: rawBox.width)
                } else {
                    effectiveSize = rawBox.size
                }
                if effectiveSize.width > 0 {
                    height = pageWidth * (effectiveSize.height / effectiveSize.width)
                } else {
                    height = defaultPageHeight
                }
            } else {
                height = defaultPageHeight
            }

            let rect = CGRect(x: margin, y: currentY, width: pageWidth, height: height)
            frames.append(rect)
            currentY += height + pageSpacing
        }

        let totalWidth = pageWidth + margin * 2
        let totalHeight = max(defaultPageHeight + margin * 2, currentY - pageSpacing + margin)
        return (frames, CGSize(width: totalWidth, height: totalHeight))
    }

    static func drawPaperPattern(
        _ template: PaperTemplate,
        paperColor: PaperColor = .white,
        in rect: CGRect,
        context: CGContext
    ) {
        context.saveGState()
        context.setFillColor(paperColor.uiColor.cgColor)
        context.fill(rect)

        let lineColor = paperColor.lineUIColor.cgColor
        let strongLineColor = paperColor.isDark
            ? UIColor(white: 1.0, alpha: 0.32).cgColor
            : UIColor(red: 0.55, green: 0.64, blue: 0.78, alpha: 0.85).cgColor
        let marginLineColor = paperColor.isDark
            ? UIColor(red: 0.95, green: 0.45, blue: 0.45, alpha: 0.35).cgColor
            : UIColor(red: 0.95, green: 0.55, blue: 0.55, alpha: 0.55).cgColor
        let labelUIColor: UIColor = paperColor.isDark
            ? UIColor(white: 1.0, alpha: 0.48)
            : UIColor(red: 0.38, green: 0.45, blue: 0.56, alpha: 0.85)

        func drawHorizontalLines(spacing: CGFloat, top: CGFloat, bottom: CGFloat, left: CGFloat, right: CGFloat) {
            context.setStrokeColor(lineColor)
            context.setLineWidth(0.9)
            var y = rect.minY + top
            while y < rect.maxY - bottom {
                context.move(to: CGPoint(x: rect.minX + left, y: y))
                context.addLine(to: CGPoint(x: rect.maxX - right, y: y))
                y += spacing
            }
            context.strokePath()
        }

        func drawLabel(_ text: String, at point: CGPoint, size: CGFloat = 11, weight: UIFont.Weight = .semibold) {
            UIGraphicsPushContext(context)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: size, weight: weight),
                .foregroundColor: labelUIColor
            ]
            (text as NSString).draw(at: point, withAttributes: attrs)
            UIGraphicsPopContext()
        }

        switch template {
        case .blank:
            break

        case .lined:
            drawHorizontalLines(spacing: 34, top: 76, bottom: 24, left: 24, right: 24)
            context.setStrokeColor(marginLineColor)
            context.setLineWidth(1.0)
            context.move(to: CGPoint(x: rect.minX + 76, y: rect.minY))
            context.addLine(to: CGPoint(x: rect.minX + 76, y: rect.maxY))
            context.strokePath()

        case .narrowLined:
            drawHorizontalLines(spacing: 25, top: 68, bottom: 24, left: 24, right: 24)
            context.setStrokeColor(marginLineColor)
            context.setLineWidth(1.0)
            context.move(to: CGPoint(x: rect.minX + 70, y: rect.minY))
            context.addLine(to: CGPoint(x: rect.minX + 70, y: rect.maxY))
            context.strokePath()

        case .wideLined:
            drawHorizontalLines(spacing: 44, top: 84, bottom: 28, left: 24, right: 24)
            context.setStrokeColor(marginLineColor)
            context.setLineWidth(1.0)
            context.move(to: CGPoint(x: rect.minX + 80, y: rect.minY))
            context.addLine(to: CGPoint(x: rect.minX + 80, y: rect.maxY))
            context.strokePath()

        case .grid:
            let step: CGFloat = 28
            context.setStrokeColor(lineColor)
            context.setLineWidth(0.75)
            var x = rect.minX + step
            while x < rect.maxX {
                context.move(to: CGPoint(x: x, y: rect.minY))
                context.addLine(to: CGPoint(x: x, y: rect.maxY))
                x += step
            }
            var y = rect.minY + step
            while y < rect.maxY {
                context.move(to: CGPoint(x: rect.minX, y: y))
                context.addLine(to: CGPoint(x: rect.maxX, y: y))
                y += step
            }
            context.strokePath()

        case .smallGrid:
            let step: CGFloat = 18
            context.setStrokeColor(lineColor)
            context.setLineWidth(0.6)
            var x = rect.minX + step
            while x < rect.maxX {
                context.move(to: CGPoint(x: x, y: rect.minY))
                context.addLine(to: CGPoint(x: x, y: rect.maxY))
                x += step
            }
            var y = rect.minY + step
            while y < rect.maxY {
                context.move(to: CGPoint(x: rect.minX, y: y))
                context.addLine(to: CGPoint(x: rect.maxX, y: y))
                y += step
            }
            context.strokePath()

        case .dotted:
            let step: CGFloat = 28
            let dotRadius: CGFloat = 1.35
            let dotColor = paperColor.isDark
                ? UIColor(white: 1.0, alpha: 0.25).cgColor
                : UIColor(red: 0.62, green: 0.68, blue: 0.76, alpha: 0.85).cgColor
            context.setFillColor(dotColor)
            var y = rect.minY + step
            while y < rect.maxY - 10 {
                var x = rect.minX + step
                while x < rect.maxX - 10 {
                    let dotRect = CGRect(
                        x: x - dotRadius,
                        y: y - dotRadius,
                        width: dotRadius * 2,
                        height: dotRadius * 2
                    )
                    context.fillEllipse(in: dotRect)
                    x += step
                }
                y += step
            }

        case .cornell:
            let headerY = rect.minY + rect.height * 0.10
            let summaryY = rect.minY + rect.height * 0.81
            let cueX = rect.minX + rect.width * 0.28

            // Ruled lines inside main note area & summary area
            drawHorizontalLines(
                spacing: max(20, rect.height * 0.028),
                top: rect.height * 0.135,
                bottom: rect.height * 0.20,
                left: rect.width * 0.30,
                right: 24
            )
            drawHorizontalLines(
                spacing: max(20, rect.height * 0.028),
                top: rect.height * 0.85,
                bottom: 24,
                left: 24,
                right: 24
            )

            // Cornell structural dividers
            context.setStrokeColor(strongLineColor)
            context.setLineWidth(1.6)
            context.move(to: CGPoint(x: rect.minX + 20, y: headerY))
            context.addLine(to: CGPoint(x: rect.maxX - 20, y: headerY))
            context.move(to: CGPoint(x: rect.minX + 20, y: summaryY))
            context.addLine(to: CGPoint(x: rect.maxX - 20, y: summaryY))
            context.move(to: CGPoint(x: cueX, y: headerY))
            context.addLine(to: CGPoint(x: cueX, y: summaryY))
            context.strokePath()

            if rect.width >= 400 {
                drawLabel("CHỦ ĐỀ / NGÀY", at: CGPoint(x: rect.minX + 26, y: rect.minY + 24))
                drawLabel("TỪ KHÓA / CÂU HỎI", at: CGPoint(x: rect.minX + 26, y: headerY + 12))
                drawLabel("NỘI DUNG GHI CHÉP", at: CGPoint(x: cueX + 16, y: headerY + 12))
                drawLabel("TÓM TẮT (SUMMARY)", at: CGPoint(x: rect.minX + 26, y: summaryY + 12))
            }

        case .twoColumn:
            let midX = rect.midX
            let headerY = rect.minY + 64
            drawHorizontalLines(spacing: 32, top: 96, bottom: 24, left: 24, right: 24)
            context.setStrokeColor(strongLineColor)
            context.setLineWidth(1.5)
            context.move(to: CGPoint(x: rect.minX + 24, y: headerY))
            context.addLine(to: CGPoint(x: rect.maxX - 24, y: headerY))
            context.move(to: CGPoint(x: midX, y: rect.minY + 24))
            context.addLine(to: CGPoint(x: midX, y: rect.maxY - 24))
            context.strokePath()

        case .checklist:
            let spacing: CGFloat = 38
            let topOffset: CGFloat = 76
            let boxSize: CGFloat = 15
            var y = rect.minY + topOffset
            context.setStrokeColor(lineColor)
            context.setLineWidth(1.0)
            while y < rect.maxY - 28 {
                let boxRect = CGRect(x: rect.minX + 32, y: y - boxSize + 2, width: boxSize, height: boxSize)
                context.stroke(boxRect)
                context.move(to: CGPoint(x: rect.minX + 58, y: y + 2))
                context.addLine(to: CGPoint(x: rect.maxX - 28, y: y + 2))
                y += spacing
            }
            context.strokePath()
            if rect.width >= 400 {
                drawLabel("DANH SÁCH VIỆC CẦN LÀM (TO-DO)", at: CGPoint(x: rect.minX + 32, y: rect.minY + 28), size: 13)
            }

        case .dailyPlanner:
            let headerY = rect.minY + 84
            let midX = rect.minX + rect.width * 0.48
            let priorityBottomY = rect.minY + rect.height * 0.42

            // Schedule lines on left
            let slotStep: CGFloat = max(24, (rect.height - 120) / 15.0)
            context.setStrokeColor(lineColor)
            context.setLineWidth(0.9)
            for i in 0..<15 {
                let y = headerY + 34 + CGFloat(i) * slotStep
                if y < rect.maxY - 24 {
                    context.move(to: CGPoint(x: rect.minX + 24, y: y))
                    context.addLine(to: CGPoint(x: midX - 16, y: y))
                    if rect.width >= 400 {
                        let hour = 7 + i
                        drawLabel(String(format: "%02d:00", hour), at: CGPoint(x: rect.minX + 26, y: y - 16), size: 10, weight: .medium)
                    }
                }
            }

            // Lines on right column
            var ry = headerY + 34
            while ry < rect.maxY - 24 {
                context.move(to: CGPoint(x: midX + 16, y: ry))
                context.addLine(to: CGPoint(x: rect.maxX - 24, y: ry))
                ry += 32
            }
            context.strokePath()

            // Structural lines
            context.setStrokeColor(strongLineColor)
            context.setLineWidth(1.5)
            context.move(to: CGPoint(x: rect.minX + 24, y: headerY))
            context.addLine(to: CGPoint(x: rect.maxX - 24, y: headerY))
            context.move(to: CGPoint(x: midX, y: headerY))
            context.addLine(to: CGPoint(x: midX, y: rect.maxY - 24))
            context.move(to: CGPoint(x: midX + 12, y: priorityBottomY))
            context.addLine(to: CGPoint(x: rect.maxX - 24, y: priorityBottomY))
            context.strokePath()

            if rect.width >= 400 {
                drawLabel("KẾ HOẠCH NGÀY (DAILY PLANNER)  •  NGÀY: ____ / ____ / ________", at: CGPoint(x: rect.minX + 26, y: rect.minY + 30), size: 13)
                drawLabel("LỊCH TRÌNH", at: CGPoint(x: rect.minX + 26, y: headerY + 10))
                drawLabel("MỤC TIÊU ƯU TIÊN", at: CGPoint(x: midX + 18, y: headerY + 10))
                drawLabel("GHI CHÚ & TỔNG KẾT", at: CGPoint(x: midX + 18, y: priorityBottomY + 10))
            }

        case .weeklyPlanner:
            let headerY = rect.minY + 76
            let bodyRect = CGRect(x: rect.minX + 24, y: headerY, width: rect.width - 48, height: rect.height - 104)
            let colW = bodyRect.width / 2.0
            let rowH = bodyRect.height / 4.0
            let dayNames = ["THỨ 2", "THỨ 3", "THỨ 4", "THỨ 5", "THỨ 6", "THỨ 7", "CHỦ NHẬT", "GHI CHÚ TUẦN"]

            context.setStrokeColor(strongLineColor)
            context.setLineWidth(1.3)
            context.stroke(bodyRect)
            context.move(to: CGPoint(x: bodyRect.midX, y: bodyRect.minY))
            context.addLine(to: CGPoint(x: bodyRect.midX, y: bodyRect.maxY))
            for r in 1..<4 {
                let y = bodyRect.minY + CGFloat(r) * rowH
                context.move(to: CGPoint(x: bodyRect.minX, y: y))
                context.addLine(to: CGPoint(x: bodyRect.maxX, y: y))
            }
            context.strokePath()

            if rect.width >= 400 {
                drawLabel("KẾ HOẠCH TUẦN (WEEKLY PLANNER)", at: CGPoint(x: rect.minX + 26, y: rect.minY + 30), size: 13)
                for idx in 0..<8 {
                    let col = idx % 2
                    let row = idx / 2
                    let origin = CGPoint(
                        x: bodyRect.minX + CGFloat(col) * colW + 12,
                        y: bodyRect.minY + CGFloat(row) * rowH + 10
                    )
                    drawLabel(dayNames[idx], at: origin, size: 11, weight: .bold)
                }
            }

        case .isometric:
            let step: CGFloat = 32
            let dx = step * cos(.pi / 6)
            let dy = step * sin(.pi / 6)
            context.setStrokeColor(lineColor)
            context.setLineWidth(0.75)

            // Vertical lines
            var x = rect.minX + dx
            while x < rect.maxX {
                context.move(to: CGPoint(x: x, y: rect.minY))
                context.addLine(to: CGPoint(x: x, y: rect.maxY))
                x += dx
            }

            // Diagonal +30 deg and -30 deg lines
            let span = rect.width + rect.height
            var offset: CGFloat = -rect.height
            while offset < span {
                let start1 = CGPoint(x: rect.minX, y: rect.minY + offset)
                let end1 = CGPoint(x: rect.maxX, y: rect.minY + offset + (rect.width / dx) * dy)
                context.move(to: start1)
                context.addLine(to: end1)

                let start2 = CGPoint(x: rect.minX, y: rect.minY + offset)
                let end2 = CGPoint(x: rect.maxX, y: rect.minY + offset - (rect.width / dx) * dy)
                context.move(to: start2)
                context.addLine(to: end2)
                offset += step
            }
            context.strokePath()

        case .musicSheet:
            let staffSpacing: CGFloat = 10
            let groupSpacing: CGFloat = 96
            var y = rect.minY + 86
            context.setStrokeColor(strongLineColor)
            context.setLineWidth(1.0)
            while y + staffSpacing * 4 < rect.maxY - 36 {
                for lineIdx in 0..<5 {
                    let ly = y + CGFloat(lineIdx) * staffSpacing
                    context.move(to: CGPoint(x: rect.minX + 32, y: ly))
                    context.addLine(to: CGPoint(x: rect.maxX - 32, y: ly))
                }
                y += groupSpacing
            }
            context.strokePath()

        case .flashcards:
            let marginX: CGFloat = 28
            let marginY: CGFloat = 44
            let cardArea = CGRect(x: rect.minX + marginX, y: rect.minY + marginY, width: rect.width - marginX * 2, height: rect.height - marginY * 2)
            let colW = cardArea.width / 2.0
            let rowH = cardArea.height / 4.0

            context.setStrokeColor(strongLineColor)
            context.setLineWidth(1.4)
            context.stroke(cardArea)
            context.move(to: CGPoint(x: cardArea.midX, y: cardArea.minY))
            context.addLine(to: CGPoint(x: cardArea.midX, y: cardArea.maxY))
            for r in 1..<4 {
                let y = cardArea.minY + CGFloat(r) * rowH
                context.move(to: CGPoint(x: cardArea.minX, y: y))
                context.addLine(to: CGPoint(x: cardArea.maxX, y: y))
            }
            context.strokePath()

            // Subtle divider inside each flashcard
            context.setStrokeColor(lineColor)
            context.setLineWidth(0.9)
            context.setLineDash(phase: 0, lengths: [5, 4])
            for r in 0..<4 {
                let midCardY = cardArea.minY + CGFloat(r) * rowH + rowH * 0.42
                context.move(to: CGPoint(x: cardArea.minX + 12, y: midCardY))
                context.addLine(to: CGPoint(x: cardArea.midX - 12, y: midCardY))
                context.move(to: CGPoint(x: cardArea.midX + 12, y: midCardY))
                context.addLine(to: CGPoint(x: cardArea.maxX - 12, y: midCardY))
            }
            context.strokePath()
        }

        context.restoreGState()
    }

    static func drawPDFPage(_ pdfPage: PDFPage, in rect: CGRect, context: CGContext) {
        context.saveGState()
        context.setFillColor(UIColor.white.cgColor)
        context.fill(rect)

        let mediaBox = pdfPage.bounds(for: .mediaBox)
        let rotation = ((pdfPage.rotation % 360) + 360) % 360
        let rotatedSize: CGSize = (rotation == 90 || rotation == 270)
            ? CGSize(width: mediaBox.height, height: mediaBox.width)
            : mediaBox.size

        guard rotatedSize.width > 0, rotatedSize.height > 0 else {
            context.restoreGState()
            return
        }

        context.translateBy(x: rect.minX, y: rect.maxY)
        context.scaleBy(x: 1.0, y: -1.0)

        let scaleX = rect.width / rotatedSize.width
        let scaleY = rect.height / rotatedSize.height
        context.scaleBy(x: scaleX, y: scaleY)

        let transform = pdfPage.transform(for: .mediaBox)
        context.concatenate(transform)

        pdfPage.draw(with: .mediaBox, to: context)
        context.restoreGState()
    }

    static func drawOverlays(
        _ overlays: NoteOverlayData,
        inCanvasRect canvasRect: CGRect,
        targetRect: CGRect,
        loadImage: (String) -> UIImage?
    ) {
        let scaleX = targetRect.width / max(1, canvasRect.width)
        let scaleY = targetRect.height / max(1, canvasRect.height)

        for item in overlays.images {
            let itemRect = CGRect(x: item.x, y: item.y, width: item.width, height: item.height)
            guard itemRect.intersects(canvasRect), let image = loadImage(item.filename) else { continue }
            let drawRect = CGRect(
                x: targetRect.minX + (itemRect.minX - canvasRect.minX) * scaleX,
                y: targetRect.minY + (itemRect.minY - canvasRect.minY) * scaleY,
                width: itemRect.width * scaleX,
                height: itemRect.height * scaleY
            )
            image.draw(in: drawRect)
        }

        for box in overlays.textBoxes {
            let boxRect = CGRect(x: box.x, y: box.y, width: box.width, height: 400)
            guard boxRect.intersects(canvasRect) else { continue }
            let drawRect = CGRect(
                x: targetRect.minX + (boxRect.minX - canvasRect.minX) * scaleX,
                y: targetRect.minY + (boxRect.minY - canvasRect.minY) * scaleY,
                width: boxRect.width * scaleX,
                height: boxRect.height * scaleY
            )
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: CGFloat(box.fontSize) * scaleX, weight: .regular),
                .foregroundColor: UIColor(hex: box.colorHex)
            ]
            (box.text as NSString).draw(in: drawRect, withAttributes: attrs)
        }
    }
}

final class SinglePageView: UIView {
    private static let renderQueue = DispatchQueue(label: "com.inkflow.pdf.render", qos: .userInitiated)

    var template: PaperTemplate = .lined {
        didSet {
            if pdfPage == nil { setNeedsDisplay() }
        }
    }
    var paperColor: PaperColor = .white {
        didSet {
            if pdfPage == nil { setNeedsDisplay() }
        }
    }
    var pdfPage: PDFPage? {
        didSet {
            pdfImageView.isHidden = (pdfPage == nil)
            if pdfPage == nil {
                pdfImageView.image = nil
                renderedScale = 0
                setNeedsDisplay()
            }
        }
    }
    var pageNumber: Int = 1 {
        didSet {
            pageNumberLabel.text = "\(pageNumber)"
        }
    }

    private let pdfImageView = UIImageView()
    private let pageNumberLabel = UILabel()
    private var renderedScale: CGFloat = 0
    private var renderGeneration: Int = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .white
        layer.cornerRadius = 4
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.09
        layer.shadowOffset = CGSize(width: 0, height: 2)
        layer.shadowRadius = 7
        isUserInteractionEnabled = false

        pdfImageView.contentMode = .scaleAspectFit
        pdfImageView.backgroundColor = .white
        pdfImageView.isHidden = true
        pdfImageView.layer.cornerRadius = 4
        pdfImageView.clipsToBounds = true
        pdfImageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        pdfImageView.frame = bounds
        addSubview(pdfImageView)

        pageNumberLabel.font = UIFont.systemFont(ofSize: 11, weight: .medium)
        pageNumberLabel.textColor = UIColor.secondaryLabel.withAlphaComponent(0.55)
        pageNumberLabel.textAlignment = .right
        pageNumberLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(pageNumberLabel)

        NSLayoutConstraint.activate([
            pageNumberLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            pageNumberLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -10)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // Precompute shadowPath so CoreAnimation avoids offscreen shadow passes at 120Hz
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: 4).cgPath
    }

    func renderPDFIfNeeded(
        targetScale: CGFloat,
        cache: NSCache<NSString, UIImage>,
        docKey: String,
        isStillVisible: @escaping () -> Bool
    ) {
        guard let page = pdfPage else { return }
        let clampedScale = min(2.5, max(1.0, (targetScale * 2.0).rounded() / 2.0))
        if pdfImageView.image != nil, abs(renderedScale - clampedScale) < 0.35 {
            return
        }

        let cacheKey = "\(docKey)_p\(pageNumber)_s\(Int(clampedScale * 10))" as NSString
        if let cached = cache.object(forKey: cacheKey) {
            pdfImageView.image = cached
            renderedScale = clampedScale
            return
        }

        // If a higher-res render isn't cached yet, show any lower-res cached image immediately
        if pdfImageView.image == nil {
            for fallbackScale in [15, 10, 20] {
                let fallbackKey = "\(docKey)_p\(pageNumber)_s\(fallbackScale)" as NSString
                if let fallback = cache.object(forKey: fallbackKey) {
                    pdfImageView.image = fallback
                    break
                }
            }
        }

        renderGeneration += 1
        let generation = renderGeneration
        let targetSize = bounds.size
        guard targetSize.width > 10, targetSize.height > 10 else { return }

        Self.renderQueue.async { [weak self] in
            guard isStillVisible() else { return }
            let format = UIGraphicsImageRendererFormat()
            format.scale = clampedScale
            format.opaque = true
            let renderer = UIGraphicsImageRenderer(size: targetSize, format: format)
            let image = renderer.image { ctx in
                PageLayoutMetrics.drawPDFPage(page, in: CGRect(origin: .zero, size: targetSize), context: ctx.cgContext)
            }
            let pixelBytes = Int(targetSize.width * clampedScale * targetSize.height * clampedScale * 4)
            cache.setObject(image, forKey: cacheKey, cost: pixelBytes)
            DispatchQueue.main.async {
                guard let self, self.renderGeneration == generation else { return }
                self.pdfImageView.image = image
                self.renderedScale = clampedScale
            }
        }
    }

    override func draw(_ rect: CGRect) {
        guard pdfPage == nil, let ctx = UIGraphicsGetCurrentContext() else { return }
        PageLayoutMetrics.drawPaperPattern(template, paperColor: paperColor, in: bounds, context: ctx)
        pageNumberLabel.textColor = paperColor.isDark
            ? UIColor(white: 1.0, alpha: 0.45)
            : UIColor.secondaryLabel.withAlphaComponent(0.55)
    }
}

enum PDFExporter {
    static func exportNoteToPDF(
        title: String,
        pageDrawings: [Int: PKDrawing],
        overlays: NoteOverlayData,
        template: PaperTemplate,
        paperColor: PaperColor,
        pageCount: Int,
        sourcePDFURL: URL?,
        loadImage: (String) -> UIImage?
    ) throws -> URL {
        let pdfDocument = sourcePDFURL.flatMap { PDFDocument(url: $0) }
        let layout = PageLayoutMetrics.computePageFrames(pageCount: pageCount, pdfDocument: pdfDocument)

        let safeTitle = title
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let filename = (safeTitle.isEmpty ? "InkFlow-Note" : safeTitle) + ".pdf"
        let outputURL = FileManager.default.temporaryDirectory.appendingPathComponent(filename)

        let renderer = UIGraphicsPDFRenderer(
            bounds: CGRect(x: 0, y: 0, width: PageLayoutMetrics.pageWidth, height: PageLayoutMetrics.defaultPageHeight)
        )
        try renderer.writePDF(to: outputURL) { rendererContext in
            for (index, canvasPageRect) in layout.frames.enumerated() {
                let pdfPageBounds = CGRect(origin: .zero, size: canvasPageRect.size)
                rendererContext.beginPage(withBounds: pdfPageBounds, pageInfo: [:])

                let cgContext = rendererContext.cgContext
                if let pdfPage = pdfDocument?.page(at: index) {
                    PageLayoutMetrics.drawPDFPage(pdfPage, in: pdfPageBounds, context: cgContext)
                } else {
                    PageLayoutMetrics.drawPaperPattern(template, paperColor: paperColor, in: pdfPageBounds, context: cgContext)
                }

                PageLayoutMetrics.drawOverlays(
                    overlays,
                    inCanvasRect: canvasPageRect,
                    targetRect: pdfPageBounds,
                    loadImage: loadImage
                )

                if let pageDrawing = pageDrawings[index], !pageDrawing.strokes.isEmpty {
                    let inkImage = pageDrawing.image(from: pdfPageBounds, scale: 2.0)
                    inkImage.draw(in: pdfPageBounds)
                }
            }
        }

        return outputURL
    }
}
