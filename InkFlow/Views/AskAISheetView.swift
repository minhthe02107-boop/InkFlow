import SwiftUI
import UIKit
import WebKit

enum AIWebProvider: String, CaseIterable, Identifiable {
    case gemini = "Gemini"
    case chatgpt = "ChatGPT"

    var id: String { rawValue }

    var url: URL {
        switch self {
        case .gemini:
            return URL(string: "https://gemini.google.com/app")!
        case .chatgpt:
            return URL(string: "https://chatgpt.com")!
        }
    }
}

@MainActor
final class AIWebViewStore: ObservableObject {
    @Published var isLoading: Bool = true
    @Published var canGoBack: Bool = false
    @Published var currentProvider: AIWebProvider = .gemini
    weak var webView: WKWebView?

    func load(provider: AIWebProvider) {
        currentProvider = provider
        webView?.load(URLRequest(url: provider.url))
    }

    func reload() {
        webView?.reload()
    }

    func goBack() {
        webView?.goBack()
    }

    func openGoogleLogin() {
        if let url = URL(string: "https://accounts.google.com/ServiceLogin?continue=https://gemini.google.com/app") {
            webView?.load(URLRequest(url: url))
        }
    }
}

struct AIWebViewRepresentable: UIViewRepresentable {
    @ObservedObject var webStore: AIWebViewStore

    func makeCoordinator() -> Coordinator {
        Coordinator(webStore: webStore)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        // Standard Safari User-Agent so Google Sign-In works inside the popup
        webView.customUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Safari/605.1.15"
        webView.allowsBackForwardNavigationGestures = true
        webStore.webView = webView
        webView.load(URLRequest(url: webStore.currentProvider.url))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        let webStore: AIWebViewStore

        init(webStore: AIWebViewStore) {
            self.webStore = webStore
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            Task { @MainActor in
                webStore.isLoading = true
                webStore.canGoBack = webView.canGoBack
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            Task { @MainActor in
                webStore.isLoading = false
                webStore.canGoBack = webView.canGoBack
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            Task { @MainActor in
                webStore.isLoading = false
            }
        }

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            // Keep Google OAuth popups inside the same WebView
            if navigationAction.targetFrame == nil {
                webView.load(navigationAction.request)
            }
            return nil
        }
    }
}

struct AskAISheetView: View {
    @Environment(\.dismiss) private var dismiss
    let capturedImage: UIImage

    @StateObject private var webStore = AIWebViewStore()
    @State private var copiedFeedback: Bool = true
    @State private var showShareImage: Bool = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Top snipped image bar
                HStack(spacing: 12) {
                    Image(uiImage: capturedImage)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 56, height: 44)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .strokeBorder(Color.purple.opacity(0.4), lineWidth: 1)
                        )

                    VStack(alignment: .leading, spacing: 2) {
                        Label(
                            copiedFeedback ? "Đã copy ảnh vùng khoanh!" : "Ảnh đã sẵn sàng",
                            systemImage: "checkmark.circle.fill"
                        )
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.green)

                        Text("Đăng nhập Gemini bên dưới → chạm ô nhập chat → chọn Dán (Paste)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }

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
                        Image(systemName: "square.and.arrow.up")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color(.secondarySystemBackground))

                if webStore.isLoading {
                    ProgressView()
                        .progressViewStyle(.linear)
                        .tint(.purple)
                } else {
                    Divider()
                }

                // Embedded Gemini / ChatGPT browser with persistent login session
                AIWebViewRepresentable(webStore: webStore)
                    .ignoresSafeArea(.container, edges: .bottom)
            }
            .navigationTitle("Hỏi AI (Đăng nhập tài khoản)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    HStack(spacing: 8) {
                        if webStore.canGoBack {
                            Button {
                                webStore.goBack()
                            } label: {
                                Image(systemName: "chevron.left")
                            }
                        }

                        Picker("AI", selection: Binding(
                            get: { webStore.currentProvider },
                            set: { webStore.load(provider: $0) }
                        )) {
                            ForEach(AIWebProvider.allCases) { provider in
                                Text(provider.rawValue).tag(provider)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 160)
                    }
                }

                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 10) {
                        Button {
                            webStore.openGoogleLogin()
                        } label: {
                            Text("Đăng nhập")
                                .font(.caption.weight(.semibold))
                        }

                        Button {
                            webStore.reload()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }

                        Button("Xong") {
                            dismiss()
                        }
                        .fontWeight(.semibold)
                    }
                }
            }
            .sheet(isPresented: $showShareImage) {
                ShareSheet(items: [capturedImage])
            }
            .onAppear {
                UIPasteboard.general.image = capturedImage
                copiedFeedback = true
            }
        }
    }
}
