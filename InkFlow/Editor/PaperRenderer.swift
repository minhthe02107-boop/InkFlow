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
        let marginLineColor = paperColor.isDark
            ? UIColor(red: 0.95, green: 0.45, blue: 0.45, alpha: 0.35).cgColor
            : UIColor(red: 0.95, green: 0.55, blue: 0.55, alpha: 0.55).cgColor

        switch template {
        case .blank:
            break

        case .lined:
            let spacing: CGFloat = 34
            let topOffset: CGFloat = 76
            context.setStrokeColor(lineColor)
            context.setLineWidth(0.9)
            var y = rect.minY + topOffset
            while y < rect.maxY - 24 {
                context.move(to: CGPoint(x: rect.minX + 24, y: y))
                context.addLine(to: CGPoint(x: rect.maxX - 24, y: y))
                y += spacing
            }
            context.strokePath()

            context.setStrokeColor(marginLineColor)
            context.setLineWidth(1.0)
            context.move(to: CGPoint(x: rect.minX + 76, y: rect.minY))
            context.addLine(to: CGPoint(x: rect.minX + 76, y: rect.maxY))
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
    var template: PaperTemplate = .lined {
        didSet { setNeedsDisplay() }
    }
    var paperColor: PaperColor = .white {
        didSet { setNeedsDisplay() }
    }
    var pdfPage: PDFPage? {
        didSet { setNeedsDisplay() }
    }
    var pageNumber: Int = 1 {
        didSet { setNeedsDisplay() }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .white
        layer.cornerRadius = 4
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.09
        layer.shadowOffset = CGSize(width: 0, height: 2)
        layer.shadowRadius = 7
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        if let pdfPage {
            PageLayoutMetrics.drawPDFPage(pdfPage, in: bounds, context: ctx)
        } else {
            PageLayoutMetrics.drawPaperPattern(template, paperColor: paperColor, in: bounds, context: ctx)
        }

        let label = "\(pageNumber)" as NSString
        let labelColor: UIColor = (pdfPage == nil && paperColor.isDark)
            ? UIColor(white: 1.0, alpha: 0.45)
            : UIColor.secondaryLabel.withAlphaComponent(0.55)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 11, weight: .medium),
            .foregroundColor: labelColor
        ]
        let size = label.size(withAttributes: attrs)
        let point = CGPoint(x: bounds.width - size.width - 14, y: bounds.height - size.height - 10)
        label.draw(at: point, withAttributes: attrs)
    }
}

enum PDFExporter {
    static func exportNoteToPDF(
        title: String,
        drawing: PKDrawing,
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

                let inkImage = drawing.image(from: canvasPageRect, scale: 2.0)
                inkImage.draw(in: pdfPageBounds)
            }
        }

        return outputURL
    }
}
