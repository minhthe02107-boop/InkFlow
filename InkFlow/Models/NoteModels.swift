import Foundation
import SwiftUI

enum PaperTemplate: String, Codable, CaseIterable, Identifiable {
    case blank
    case lined
    case grid
    case dotted

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .blank: return "Giấy trắng"
        case .lined: return "Kẻ ngang"
        case .grid: return "Ô ly"
        case .dotted: return "Chấm bi"
        }
    }

    var systemImage: String {
        switch self {
        case .blank: return "doc"
        case .lined: return "text.alignleft"
        case .grid: return "grid"
        case .dotted: return "circle.grid.3x3"
        }
    }
}

struct Subject: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var colorHex: String
    var icon: String
    var createdAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        colorHex: String = "#347EF1",
        icon: String = "folder.fill",
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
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
    var pageCount: Int
    var hasPDF: Bool
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        title: String,
        subjectId: UUID? = nil,
        template: PaperTemplate = .lined,
        pageCount: Int = 1,
        hasPDF: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.subjectId = subjectId
        self.template = template
        self.pageCount = max(1, pageCount)
        self.hasPDF = hasPDF
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

struct LibraryMetadata: Codable {
    var subjects: [Subject]
    var notes: [NoteItem]
}

enum SidebarSelection: Hashable {
    case allNotes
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
}
