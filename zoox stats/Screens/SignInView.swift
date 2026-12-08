import SwiftUI
import WebKit

struct SignInView: View {
    @Environment(RideStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?
    @State private var attempt = 0
    @State private var handled = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                if !ZooxConfig.isConfigured {
                    Notice(tone: .warn, text: "Zoox sign-in isn't configured. Fill in the four Firebase values in ZooxSecrets.swift and rebuild.")
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                    Spacer()
                } else {
                    if let error {
                        VStack(spacing: 8) {
                            Notice(tone: .error, text: error)
                            Button("Try again", action: retry)
                                .buttonStyle(.bordered)
                                .frame(maxWidth: .infinity)
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 12)
                    }
                    SignInWebView(onMessage: handle, onLoadError: {
                        error = "Could not load the Zoox sign-in page. Check your connection and try again."
                    })
                    .id(attempt)
                    .clipShape(.rect(cornerRadius: 20, style: .continuous))
                    .padding(.horizontal, 12)
                }
                Text("This page talks to Zoox's own sign-in service. Your code and session stay on this device.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 8)
            }
            .background(Palette.background)
            .navigationTitle("Connect Zoox")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        .interactiveDismissDisabled(handled)
    }

    private func retry() {
        handled = false
        error = nil
        attempt += 1
    }

    private func handle(_ body: String) {
        guard !handled, let data = body.data(using: .utf8),
              let d = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        switch d["type"] as? String {
        case "error":
            error = d["message"] as? String ?? "Zoox sign-in could not be completed."
        case "success":
            guard let access = d["accessToken"] as? String, !access.isEmpty,
                  let refresh = d["refreshToken"] as? String, !refresh.isEmpty,
                  let expires = d["expiresAt"] as? Double, expires.isFinite else {
                error = "Zoox returned an incomplete sign-in."
                return
            }
            handled = true
            let tokens = ZooxTokens(
                accessToken: access,
                refreshToken: refresh,
                expiresAt: Date(timeIntervalSince1970: expires / 1000),
                phoneNumber: d["phoneNumber"] as? String
            )
            Task {
                // Save the session first, then close and let the sync run behind the sheet.
                Task { await store.connect(tokens) }
                dismiss()
            }
        default:
            break
        }
    }
}

/// The Firebase phone-auth page, in a web view that may only reach Firebase's and Google's hosts.
private struct SignInWebView: UIViewRepresentable {
    let onMessage: (String) -> Void
    let onLoadError: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.userContentController.add(WeakHandler(context.coordinator), name: "zoox")
        let web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = context.coordinator
        web.isOpaque = false
        web.backgroundColor = UIColor(red: 0x0B / 255, green: 0x0F / 255, blue: 0x10 / 255, alpha: 1)
        web.scrollView.backgroundColor = web.backgroundColor
        web.loadHTMLString(SignInPage.html(), baseURL: ZooxConfig.authOrigin)
        return web
    }

    func updateUIView(_ web: WKWebView, context: Context) {
        context.coordinator.parent = self
    }

    static func dismantleUIView(_ web: WKWebView, coordinator: Coordinator) {
        web.configuration.userContentController.removeScriptMessageHandler(forName: "zoox")
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var parent: SignInWebView
        init(_ parent: SignInWebView) { self.parent = parent }

        private static let allowedHosts = ["firebaseapp.com", "google.com", "gstatic.com", "googleapis.com", "recaptcha.net"]

        static func isAllowed(_ url: URL?) -> Bool {
            guard let url else { return false }
            if url.scheme == "about" { return true }
            guard url.scheme == "https", let host = url.host?.lowercased() else { return false }
            return allowedHosts.contains { host == $0 || host.hasSuffix("." + $0) }
        }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            Self.isAllowed(action.request.url) ? .allow : .cancel
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            if (error as NSError).code == NSURLErrorCancelled { return }
            parent.onLoadError()
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let body = message.body as? String else { return }
            parent.onMessage(body)
        }
    }

    /// The content controller keeps its handlers alive; this keeps it from keeping the coordinator alive.
    private final class WeakHandler: NSObject, WKScriptMessageHandler {
        weak var target: WKScriptMessageHandler?
        init(_ target: WKScriptMessageHandler) { self.target = target }
        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            target?.userContentController(controller, didReceive: message)
        }
    }
}
