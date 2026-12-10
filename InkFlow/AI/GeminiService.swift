import Foundation
import UIKit

enum GeminiError: LocalizedError {
    case missingAPIKey
    case invalidImage
    case invalidURL
    case serverError(String)
    case emptyResponse

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "Bạn chưa nhập Gemini API Key. Hãy bấm nút Cài đặt (⚙️) ở góc trên để dán API Key miễn phí từ Google AI Studio."
        case .invalidImage:
            return "Không thể xử lý ảnh vùng đã chọn."
        case .invalidURL:
            return "Đường dẫn API không hợp lệ."
        case .serverError(let msg):
            return "Lỗi từ Gemini: \(msg)"
        case .emptyResponse:
            return "AI không trả về nội dung nào."
        }
    }
}

enum GeminiSettings {
    private static let apiKeyStorageKey = "inkflow_gemini_api_key"
    private static let modelStorageKey = "inkflow_gemini_model"
    static let defaultModel = "gemini-2.5-flash"

    static var apiKey: String {
        get { UserDefaults.standard.string(forKey: apiKeyStorageKey) ?? "" }
        set { UserDefaults.standard.set(newValue.trimmingCharacters(in: .whitespacesAndNewlines), forKey: apiKeyStorageKey) }
    }

    static var modelName: String {
        get {
            let stored = UserDefaults.standard.string(forKey: modelStorageKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return stored.isEmpty ? defaultModel : stored
        }
        set {
            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            UserDefaults.standard.set(trimmed.isEmpty ? defaultModel : trimmed, forKey: modelStorageKey)
        }
    }
}

struct GeminiService {
    static func ask(image: UIImage, prompt: String) async throws -> String {
        let key = GeminiSettings.apiKey
        guard !key.isEmpty else { throw GeminiError.missingAPIKey }

        guard let jpegData = image.jpegData(compressionQuality: 0.85) else {
            throw GeminiError.invalidImage
        }
        let base64Image = jpegData.base64EncodedString()

        let model = GeminiSettings.modelName
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent?key=\(key)") else {
            throw GeminiError.invalidURL
        }

        let payload: [String: Any] = [
            "contents": [
                [
                    "parts": [
                        ["text": prompt],
                        [
                            "inline_data": [
                                "mime_type": "image/jpeg",
                                "data": base64Image
                            ]
                        ]
                    ]
                ]
            ]
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 45
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await URLSession.shared.data(for: request)

        if let httpResponse = response as? HTTPURLResponse, !(200...299).contains(httpResponse.statusCode) {
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let err = json["error"] as? [String: Any],
               let message = err["message"] as? String {
                throw GeminiError.serverError(message)
            }
            throw GeminiError.serverError("HTTP \(httpResponse.statusCode)")
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let candidates = json["candidates"] as? [[String: Any]],
              let firstCandidate = candidates.first,
              let content = firstCandidate["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]] else {
            throw GeminiError.emptyResponse
        }

        let text = parts.compactMap { $0["text"] as? String }.joined(separator: "\n")
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw GeminiError.emptyResponse
        }
        return text
    }
}
