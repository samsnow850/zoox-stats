import AppKit
import WebKit

/// Exercise the real HTML in WebKit, entirely offline. No Firebase SDK or network requests.
@main @MainActor
final class SignInLayout: NSObject, WKNavigationDelegate {
    private let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 320, height: 760))
    static func main() {
        _ = NSApplication.shared
        let test = SignInLayout()
        test.web.navigationDelegate = test
        let html = SignInPage.html().replacingOccurrences(of: #"<script src=[^>]+></script>"#, with: "", options: .regularExpression)
        precondition(!html.contains("<script src"))
        let fixture = """
        <script>
        window.firebase = { initializeApp() {}, auth() {
            return {useDeviceLanguage(){}, signInWithPhoneNumber(number) {
                window.sentTo = number;
                return Promise.resolve({confirm: () => Promise.reject({code:'auth/invalid-verification-code'})});
            }};
        }};
        firebase.auth.RecaptchaVerifier = function(_, options) {
            window.testEvents = options;
            this.render = () => Promise.resolve(1);
        };
        </script>
        """
        test.web.loadHTMLString(html.replacingOccurrences(of: "</head>", with: fixture + "</head>"), baseURL: nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 25) { exit(2) }
        withExtendedLifetime(test) { RunLoop.main.run() }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Task {
            do {
                for width in [320, 390, 768] {
                    web.frame.size.width = CGFloat(width)
                    let fits = try await web.evaluateJavaScript("document.documentElement.scrollWidth <= window.innerWidth")
                    precondition(fits as? Bool == true)
                }
                let result = try await web.callAsyncJavaScript("""
                    const el = id => document.getElementById(id);
                    const set = (id,value) => { el(id).value=value; el(id).dispatchEvent(new Event('input')); };
                    if (!el('send').disabled) return 'initial';
                    testEvents.callback();
                    set('phone','123');
                    el('send').click();
                    if (!el('status').textContent.includes('10-digit')) return 'validation';
                    set('phone','+1 202 555 0100');
                    el('send').click();
                    await Promise.resolve();
                    if (sentTo !== '+12025550100' || el('code-step').hidden) return 'phone';
                    set('code','12 3456');
                    await new Promise(resolve=>setTimeout(resolve,10));
                    if (!el('status').textContent.includes("didn't work")) return 'error';
                    el('restart').click();
                    if (el('phone-step').hidden || el('code').value || !el('send').disabled) return 'restart';
                    return 'passed';
                """, arguments: [:], in: nil, contentWorld: .page)
                print("Sign-in layout and validation", result ?? "nil")
                exit(result as? String == "passed" ? 0 : 1)
            } catch { print(error); exit(1) }
        }
    }
}
