import Foundation
import SwiftUI
import UIKit

enum PaperTemplate: String, Codable, CaseIterable, Identifiable {
    case blank
    case lined
    case narrowLined
    case wideLined
    case grid
    case smallGrid
    case dotted
    case cornell
    case twoColumn
    case checklist
    case dailyPlanner
    case weeklyPlanner
    case isometric
    case musicSheet
    case flashcards

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .blank: return "Giấy trắng"
        case .lined: return "Kẻ ngang chuẩn"
        case .narrowLined: return "Kẻ ngang hẹp"
        case .wideLined: return "Kẻ ngang rộng"
        case .grid: return "Ô ly chuẩn"
        case .smallGrid: return "Ô ly nhỏ (5mm)"
        case .dotted: return "Chấm bi"
        case .cornell: return "Cornell Notes"
        case .twoColumn: return "Chia 2 cột"
        case .checklist: return "To-Do Checklist"
        case .dailyPlanner: return "Kế hoạch ngày"
        case .weeklyPlanner: return "Kế hoạch tuần"
        case .isometric: return "Lưới 3D Isometric"
        case .musicSheet: return "Khuông nhạc"
        case .flashcards: return "Thẻ học từ vựng"
        }
    }

    var systemImage: String {
        switch self {
        case .blank: return "doc"
        case .lined: return "text.alignleft"
        case .narrowLined: return "line.3.horizontal"
        case .wideLined: return "text.justify"
        case .grid: return "grid"
        case .smallGrid: return "squareshape.split.3x3"
        case .dotted: return "circle.grid.3x3"
        case .cornell: return "sidebar.left"
        case .twoColumn: return "rectangle.split.2x1"
        case .checklist: return "checklist"
        case .dailyPlanner: return "calendar.day.timeline.left"
        case .weeklyPlanner: return "calendar"
        case .isometric: return "cube"
        case .musicSheet: return "music.note.list"
        case .flashcards: return "rectangle.grid.2x2"
        }
    }
}

enum PaperColor: String, Codable, CaseIterable, Identifiable {
    case white
    case cream
    case vintage
    case dark
    case charcoal
    case softBlue
    case softMint

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .white: return "Trắng"
        case .cream: return "Kem dịu"
        case .vintage: return "Cổ điển"
        case .dark: return "Đen tối"
        case .charcoal: return "Xám than"
        case .softBlue: return "Xanh nhạt"
        case .softMint: return "Xanh mint"
        }
    }

    var uiColor: UIColor {
        switch self {
        case .white: return .white
        case .cream: return UIColor(red: 0.99, green: 0.97, blue: 0.91, alpha: 1.0)
        case .vintage: return UIColor(red: 0.95, green: 0.91, blue: 0.82, alpha: 1.0)
        case .dark: return UIColor(red: 0.11, green: 0.12, blue: 0.14, alpha: 1.0)
        case .charcoal: return UIColor(red: 0.18, green: 0.19, blue: 0.22, alpha: 1.0)
        case .softBlue: return UIColor(red: 0.93, green: 0.96, blue: 1.0, alpha: 1.0)
        case .softMint: return UIColor(red: 0.92, green: 0.98, blue: 0.94, alpha: 1.0)
        }
    }

    var swiftUIColor: Color {
        Color(uiColor)
    }

    var lineUIColor: UIColor {
        switch self {
        case .dark, .charcoal:
            return UIColor(white: 1.0, alpha: 0.17)
        case .cream, .vintage:
            return UIColor(red: 0.72, green: 0.66, blue: 0.55, alpha: 0.65)
        case .softMint:
            return UIColor(red: 0.62, green: 0.78, blue: 0.68, alpha: 0.65)
        default:
            return UIColor(red: 0.76, green: 0.83, blue: 0.92, alpha: 0.75)
        }
    }

    var isDark: Bool {
        self == .dark || self == .charcoal
    }
}

enum PenStyle: String, Codable, CaseIterable, Identifiable {
    case ballpoint
    case fountain
    case pencil
    case monoline

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .ballpoint: return "Bút bi"
        case .fountain: return "Bút máy"
        case .pencil: return "Bút chì"
        case .monoline: return "Bút đều nét"
        }
    }

    var systemImage: String {
        switch self {
        case .ballpoint: return "pencil.tip"
        case .fountain: return "paintbrush.pointed.fill"
        case .pencil: return "pencil"
        case .monoline: return "scribble.variable"
        }
    }
}

enum EditorToolMode: String, Equatable {
    case pen
    case highlighter
    case eraserObject
    case eraserPixel
    case lasso
    case hand
    case text
    case copyImage
    case snipAI
}

struct FavoritePenPreset: Identifiable, Codable, Equatable {
    var id: UUID
    var style: PenStyle
    var colorHex: String
    var width: Double
    var opacity: Double
    var isHighlighter: Bool

    init(
        id: UUID = UUID(),
        style: PenStyle = .ballpoint,
        colorHex: String,
        width: Double,
        opacity: Double = 1.0,
        isHighlighter: Bool = false
    ) {
        self.id = id
        self.style = style
        self.colorHex = colorHex
        self.width = width
        self.opacity = opacity
        self.isHighlighter = isHighlighter
    }

    static let defaults: [FavoritePenPreset] = [
        FavoritePenPreset(style: .ballpoint, colorHex: "#1C1C1E", width: 2.5, opacity: 1.0, isHighlighter: false),
        FavoritePenPreset(style: .ballpoint, colorHex: "#007AFF", width: 3.0, opacity: 1.0, isHighlighter: false),
        FavoritePenPreset(style: .fountain, colorHex: "#FF3B30", width: 3.5, opacity: 1.0, isHighlighter: false),
        FavoritePenPreset(style: .ballpoint, colorHex: "#34C759", width: 3.0, opacity: 0.85, isHighlighter: false),
        FavoritePenPreset(style: .monoline, colorHex: "#FFE600", width: 20.0, opacity: 0.35, isHighlighter: true)
    ]
}

struct NoteTextBox: Identifiable, Codable, Equatable {
    var id: UUID
    var text: String
    var x: Double
    var y: Double
    var width: Double
    var fontSize: Double
    var colorHex: String

    init(
        id: UUID = UUID(),
        text: String = "Nhập văn bản...",
        x: Double = 100,
        y: Double = 140,
        width: Double = 280,
        fontSize: Double = 20,
        colorHex: String = "#1C1C1E"
    ) {
        self.id = id
        self.text = text
        self.x = x
        self.y = y
        self.width = width
        self.fontSize = fontSize
        self.colorHex = colorHex
    }
}

struct NoteImageItem: Identifiable, Codable, Equatable {
    var id: UUID
    var filename: String
    var x: Double
    var y: Double
    var width: Double
    var height: Double

    init(
        id: UUID = UUID(),
        filename: String,
        x: Double = 120,
        y: Double = 200,
        width: Double = 260,
        height: Double = 200
    ) {
        self.id = id
        self.filename = filename
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

struct NoteOverlayData: Codable, Equatable {
    var textBoxes: [NoteTextBox] = []
    var images: [NoteImageItem] = []
}

struct DividerGroup: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var createdAt: Date

    init(id: UUID = UUID(), name: String, createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
    }
}

struct Subject: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var dividerId: UUID?
    var colorHex: String
    var icon: String
    var createdAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        dividerId: UUID? = nil,
        colorHex: String = "#347EF1",
        icon: String = "folder.fill",
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.dividerId = dividerId
        self.colorHex = colorHex
        self.icon = icon
        self.createdAt = createdAt
    }

    var color: Color {
        Color(hex: colorHex)
    }
}

struct NoteItem: Identifiable, Codable, Hashable {
    var id: UUID
    var title: String
    var subjectId: UUID?
    var template: PaperTemplate
    var paperColor: PaperColor
    var pageCount: Int
    var hasPDF: Bool
    var hasAudio: Bool
    var isFavorite: Bool
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        title: String,
        subjectId: UUID? = nil,
        template: PaperTemplate = .lined,
        paperColor: PaperColor = .white,
        pageCount: Int = 1,
        hasPDF: Bool = false,
        hasAudio: Bool = false,
        isFavorite: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.subjectId = subjectId
        self.template = template
        self.paperColor = paperColor
        self.pageCount = max(1, pageCount)
        self.hasPDF = hasPDF
        self.hasAudio = hasAudio
        self.isFavorite = isFavorite
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case id, title, subjectId, template, paperColor, pageCount, hasPDF, hasAudio, isFavorite, createdAt, updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        subjectId = try c.decodeIfPresent(UUID.self, forKey: .subjectId)
        template = try c.decodeIfPresent(PaperTemplate.self, forKey: .template) ?? .lined
        paperColor = try c.decodeIfPresent(PaperColor.self, forKey: .paperColor) ?? .white
        pageCount = max(1, try c.decodeIfPresent(Int.self, forKey: .pageCount) ?? 1)
        hasPDF = try c.decodeIfPresent(Bool.self, forKey: .hasPDF) ?? false
        hasAudio = try c.decodeIfPresent(Bool.self, forKey: .hasAudio) ?? false
        isFavorite = try c.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }
}

struct LibraryMetadata: Codable {
    var dividers: [DividerGroup]
    var subjects: [Subject]
    var notes: [NoteItem]

    enum CodingKeys: String, CodingKey {
        case dividers, subjects, notes
    }

    init(dividers: [DividerGroup] = [], subjects: [Subject], notes: [NoteItem]) {
        self.dividers = dividers
        self.subjects = subjects
        self.notes = notes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        dividers = try c.decodeIfPresent([DividerGroup].self, forKey: .dividers) ?? []
        subjects = try c.decodeIfPresent([Subject].self, forKey: .subjects) ?? []
        notes = try c.decodeIfPresent([NoteItem].self, forKey: .notes) ?? []
    }
}

enum SidebarSelection: Hashable {
    case allNotes
    case recent
    case favorites
    case unfiled
    case subject(UUID)
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        switch cleaned.count {
        case 6:
            (r, g, b) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        default:
            (r, g, b) = (52, 126, 241)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255.0,
            green: Double(g) / 255.0,
            blue: Double(b) / 255.0,
            opacity: 1.0
        )
    }
}

extension UIColor {
    convenience init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        switch cleaned.count {
        case 6:
            (r, g, b) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        default:
            (r, g, b) = (28, 28, 30)
        }
        self.init(
            red: CGFloat(r) / 255.0,
            green: CGFloat(g) / 255.0,
            blue: CGFloat(b) / 255.0,
            alpha: 1.0
        )
    }
}

enum SubjectPalette {
    static let colors: [String] = [
        "#347EF1", // Blue
        "#34C759", // Green
        "#FF9500", // Orange
        "#FF3B30", // Red
        "#AF52DE", // Purple
        "#00C7BE", // Teal
        "#FF2D55", // Pink
        "#8E8E93"  // Gray
    ]

    static let icons: [String] = [
        "folder.fill",
        "book.fill",
        "graduationcap.fill",
        "briefcase.fill",
        "lightbulb.fill",
        "pencil.and.outline",
        "doc.text.fill",
        "star.fill"
    ]

    static let inkColors: [String] = [
        "#1C1C1E", // Black
        "#007AFF", // Blue
        "#FF3B30", // Red
        "#34C759", // Green
        "#AF52DE", // Purple
        "#FF9500", // Orange
        "#FFFFFF"  // White (for Dark Paper)
    ]

    static let highlighterColors: [String] = [
        "#FFE600", // Yellow
        "#7CFF6B", // Neon Green
        "#66D9FF", // Sky Blue
        "#FF8AD8", // Pink
        "#FFB347"  // Peach
    ]
}
