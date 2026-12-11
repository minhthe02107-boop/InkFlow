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

struct FloatingAIWindowView: View {
    let capturedImage: UIImage
    let containerSize: CGSize
    let onClose: () -> Void

    @StateObject private var webStore = AIWebViewStore()
    @State private var copiedFeedback: Bool = true
    @State private var showShareImage: Bool = false

    @State private var windowSize: CGSize = CGSize(width: 460, height: 580)
    @State private var windowOffset: CGSize = .zero
    @State private var dragStartOffset: CGSize = .zero
    @State private var resizeStartSize: CGSize = CGSize(width: 460, height: 580)

    private var maxW: CGFloat { max(360, containerSize.width - 24) }
    private var maxH: CGFloat { max(420, containerSize.height - 24) }

    var body: some View {
        let clampedW = min(max(340, windowSize.width), maxW)
        let clampedH = min(max(380, windowSize.height), maxH)

        VStack(spacing: 0) {
            // Draggable Window Title Bar
            HStack(spacing: 8) {
                Image(systemName: "line.3.horizontal")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)

                Picker("AI", selection: Binding(
                    get: { webStore.currentProvider },
                    set: { webStore.load(provider: $0) }
                )) {
                    ForEach(AIWebProvider.allCases) { provider in
                        Text(provider.rawValue).tag(provider)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 150)

                Spacer()

                // Quick size presets
                Menu {
                    Button("Cửa sổ nhỏ (360×460)") {
                        withAnimation(.spring(response: 0.25)) {
                            windowSize = CGSize(width: 360, height: 460)
                        }
                    }
                    Button("Cửa sổ vừa (480×600)") {
                        withAnimation(.spring(response: 0.25)) {
                            windowSize = CGSize(width: 480, height: 600)
                        }
                    }
                    Button("Mở rộng lớn") {
                        withAnimation(.spring(response: 0.25)) {
                            windowSize = CGSize(width: maxW, height: maxH)
                            windowOffset = .zero
                        }
                    }
                } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.caption.weight(.semibold))
                        .padding(6)
                        .background(Color(.tertiarySystemFill))
                        .clipShape(Circle())
                }

                Button("Đăng nhập") {
                    webStore.openGoogleLogin()
                }
                .font(.caption.weight(.semibold))
                .buttonStyle(.bordered)
                .controlSize(.mini)

                Button {
                    webStore.reload()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption.weight(.semibold))
                }

                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Color(.secondarySystemBackground))
            .contentShape(Rectangle())
            .gesture(
                DragGesture()
                    .onChanged { value in
                        windowOffset = CGSize(
                            width: dragStartOffset.width + value.translation.width,
                            height: dragStartOffset.height + value.translation.height
                        )
                    }
                    .onEnded { _ in
                        dragStartOffset = windowOffset
                    }
            )

            // Snipped image quick strip
            HStack(spacing: 10) {
                Image(uiImage: capturedImage)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 44, height: 34)
                    .background(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.purple.opacity(0.35), lineWidth: 1))

                VStack(alignment: .leading, spacing: 1) {
                    Text(copiedFeedback ? "Đã copy ảnh vùng khoanh!" : "Ảnh sẵn sàng")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.green)
                    Text("Chạm ô chat → Dán (Paste) • Kéo góc phải dưới để thu phóng")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer()

                Button("Copy lại") {
                    UIPasteboard.general.image = capturedImage
                    copiedFeedback = true
                }
                .font(.caption2.weight(.semibold))
                .buttonStyle(.bordered)
                .controlSize(.mini)

                Button {
                    showShareImage = true
                } label: {
                    Image(systemName: "square.and.arrow.up")
                        .font(.caption2)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color(.tertiarySystemBackground))

            if webStore.isLoading {
                ProgressView()
                    .progressViewStyle(.linear)
                    .tint(.purple)
            } else {
                Divider()
            }

            ZStack(alignment: .bottomTrailing) {
                AIWebViewRepresentable(webStore: webStore)

                // Bottom-Right Resize Handle
                Image(systemName: "arrow.down.right.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.purple.opacity(0.85))
                    .background(Circle().fill(.ultraThinMaterial))
                    .padding(8)
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                windowSize = CGSize(
                                    width: min(maxW, max(340, resizeStartSize.width + value.translation.width)),
                                    height: min(maxH, max(380, resizeStartSize.height + value.translation.height))
                                )
                            }
                            .onEnded { _ in
                                resizeStartSize = windowSize
                            }
                    )
            }
        }
        .frame(width: clampedW, height: clampedH)
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.24), radius: 22, x: 0, y: 10)
        .offset(windowOffset)
        .onAppear {
            UIPasteboard.general.image = capturedImage
            copiedFeedback = true
            let initW = min(maxW, max(380, containerSize.width * 0.48))
            let initH = min(maxH, max(460, containerSize.height * 0.72))
            windowSize = CGSize(width: initW, height: initH)
            resizeStartSize = windowSize
        }
        .sheet(isPresented: $showShareImage) {
            ShareSheet(items: [capturedImage])
        }
    }
}
