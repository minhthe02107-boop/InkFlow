import SwiftUI
import UIKit

struct AskAISheetView: View {
    @Environment(\.dismiss) private var dismiss
    let capturedImage: UIImage

    @State private var prompt: String = "Giải thích nội dung trong ảnh này thật dễ hiểu bằng tiếng Việt."
    @State private var responseText: String = ""
    @State private var isLoading: Bool = false
    @State private var errorMessage: String?
    @State private var copiedFeedback: Bool = true
    @State private var showShareImage: Bool = false
    @State private var showAPISettings: Bool = false
    @State private var draftAPIKey: String = GeminiSettings.apiKey
    @State private var draftModel: String = GeminiSettings.modelName

    private let quickPrompts: [(title: String, prompt: String)] = [
        ("Giải bài tập", "Giải chi tiết từng bước bài tập trong ảnh này bằng tiếng Việt."),
        ("Giải thích", "Giải thích khái niệm / nội dung trong ảnh này thật dễ hiểu bằng tiếng Việt."),
        ("Tóm tắt", "Tóm tắt các ý chính trong ảnh này thành gạch đầu dòng ngắn gọn bằng tiếng Việt."),
        ("Dịch sang tiếng Việt", "Dịch toàn bộ nội dung chữ trong ảnh này sang tiếng Việt tự nhiên.")
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Captured image preview
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Label(
                                copiedFeedback ? "Đã copy ảnh vào bộ nhớ tạm (Clipboard)" : "Ảnh vùng đã chọn",
                                systemImage: copiedFeedback ? "checkmark.circle.fill" : "photo"
                            )
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(copiedFeedback ? .green : .secondary)

                            Spacer()

                            Button {
                                UIPasteboard.general.image = capturedImage
                                copiedFeedback = true
                            } label: {
                                Label("Copy lại", systemImage: "doc.on.doc")
                                    .font(.caption.weight(.semibold))
                            }
                            .buttonStyle(.bordered)

                            Button {
                                showShareImage = true
                            } label: {
                                Label("Chia sẻ", systemImage: "square.and.arrow.up")
                                    .font(.caption.weight(.semibold))
                            }
                            .buttonStyle(.bordered)
                        }

                        Image(uiImage: capturedImage)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity, maxHeight: 220)
                            .background(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .strokeBorder(Color.secondary.opacity(0.25), lineWidth: 1)
                            )
                    }

                    // Quick prompt chips
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(quickPrompts, id: \.title) { item in
                                Button(item.title) {
                                    prompt = item.prompt
                                    Task { await runAskAI() }
                                }
                                .buttonStyle(.bordered)
                                .tint(.accentColor)
                            }
                        }
                    }

                    // Custom question input
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Câu hỏi gửi AI")
                            .font(.subheadline.weight(.semibold))

                        HStack(alignment: .bottom, spacing: 8) {
                            TextField("Nhập câu hỏi của bạn...", text: $prompt, axis: .vertical)
                                .textFieldStyle(.roundedBorder)
                                .lineLimit(2...5)

                            Button {
                                Task { await runAskAI() }
                            } label: {
                                if isLoading {
                                    ProgressView()
                                        .frame(width: 24, height: 24)
                                } else {
                                    Image(systemName: "sparkles")
                                        .font(.headline)
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(isLoading || prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }

                    if let errorMessage {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(errorMessage)
                                .font(.callout)
                                .foregroundStyle(.red)
                            if GeminiSettings.apiKey.isEmpty {
                                Button("Nhập Gemini API Key ngay") {
                                    draftAPIKey = GeminiSettings.apiKey
                                    draftModel = GeminiSettings.modelName
                                    showAPISettings = true
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.red.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }

                    if !responseText.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Label("Trả lời từ AI", systemImage: "sparkles")
                                    .font(.headline)
                                Spacer()
                                Button {
                                    UIPasteboard.general.string = responseText
                                } label: {
                                    Label("Copy chữ", systemImage: "doc.on.doc")
                                        .font(.caption)
                                }
                                .buttonStyle(.bordered)
                            }

                            Text(responseText)
                                .font(.body)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(14)
                        .background(Color(.secondarySystemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding()
            }
            .navigationTitle("Copy & Hỏi AI")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        draftAPIKey = GeminiSettings.apiKey
                        draftModel = GeminiSettings.modelName
                        showAPISettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .help("Cài đặt Gemini API Key")
                }

                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Xong") { dismiss() }
                }
            }
            .sheet(isPresented: $showShareImage) {
                ShareSheet(items: [capturedImage])
            }
            .sheet(isPresented: $showAPISettings) {
                NavigationStack {
                    Form {
                        Section {
                            SecureField("Dán Gemini API Key vào đây...", text: $draftAPIKey)
                            TextField("Model (mặc định: gemini-2.5-flash)", text: $draftModel)
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.never)
                        } header: {
                            Text("Google Gemini API")
                        } footer: {
                            Text("Bạn có thể lấy API Key miễn phí tại aistudio.google.com/apikey. Nếu không nhập key, ảnh đã khoanh vùng vẫn tự động copy vào Clipboard để bạn dán sang ChatGPT hoặc Gemini.")
                        }
                    }
                    .navigationTitle("Cài đặt AI")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Hủy") { showAPISettings = false }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Lưu") {
                                GeminiSettings.apiKey = draftAPIKey
                                GeminiSettings.modelName = draftModel
                                showAPISettings = false
                                errorMessage = nil
                            }
                        }
                    }
                }
            }
        }
    }

    private func runAskAI() async {
        isLoading = true
        errorMessage = nil
        do {
            let answer = try await GeminiService.ask(image: capturedImage, prompt: prompt)
            responseText = answer
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }
}
