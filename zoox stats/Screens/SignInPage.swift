import Foundation

/// Self-contained sign-in page for the web view. It runs Firebase phone auth (SMS code and
/// reCAPTCHA) against Zoox's Firebase project and posts the result to the "zoox" message handler:
///   { type: 'success', accessToken, refreshToken, expiresAt (ms), phoneNumber }
///   { type: 'error', message }
/// The Firebase SDK scripts are pinned with Subresource Integrity hashes for version 10.14.1.
/// If you change ZooxConfig.firebaseSDKVersion, recompute them:
///   curl -s https://www.gstatic.com/firebasejs/<ver>/firebase-app-compat.js | openssl dgst -sha384 -binary | openssl base64 -A
enum SignInPage {
    static func html() -> String {
        let values = [
            ("apiKey", ZooxConfig.apiKey),
            ("authDomain", ZooxConfig.authDomain),
            ("projectId", ZooxConfig.projectId),
            ("messagingSenderId", ZooxConfig.messagingSenderId),
        ]
        let config = JSON.object(values.map { (key: $0.0, value: JSON.string($0.1)) }).serialized
            .replacingOccurrences(of: "<", with: "\\u003c")

        return #"""
<!doctype html>
<html>
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
<style>
html,body{margin:0;min-height:100%;background:#0b0f10;color:#f5f7f7;font-family:-apple-system,BlinkMacSystemFont,sans-serif}
*{box-sizing:border-box}
main{max-width:480px;margin:auto;padding:28px 20px 40px}
.mark{color:#2ad2c9;font-size:12px;font-weight:800;letter-spacing:3px}
h1{font-size:24px;line-height:1.15;margin:12px 0 8px}
.lede,.legal,#status{color:#9ca7a7;font-size:14px;line-height:1.45}
.legal{font-size:11px;margin-top:20px}
label{display:block;margin:22px 0 8px;color:#8d9999;font:600 10px ui-monospace,SFMono-Regular,monospace;letter-spacing:1px}
input{width:100%;height:52px;border:1px solid #394141;border-radius:8px;background:#1b1f20;color:#fff;padding:0 14px;font-size:17px}
.row{display:flex;gap:8px}
.row #cc{width:76px;flex-shrink:0;text-align:center;padding:0 6px}
.row #phone{flex:1;min-width:0}
.hint{color:#8d9999;font-size:12px;line-height:1.4;margin:8px 0 0}
#code{letter-spacing:10px;text-align:center;font-size:22px;font-weight:600}
button{width:100%;height:50px;margin-top:14px;border:0;border-radius:8px;background:#2ad2c9;color:#0b1414;font-size:14px;font-weight:700}
button:disabled{opacity:.4}
button.ghost{background:transparent;color:#9ca7a7;border:1px solid #394141;font-weight:600}
#recaptcha{margin-top:16px;min-height:78px}
#status.error{color:#ff7f7f}
#status{margin-top:16px}
</style>
<script src="https://www.gstatic.com/firebasejs/\#(ZooxConfig.firebaseSDKVersion)/firebase-app-compat.js" integrity="sha384-ZaR6mWzmJtrRibZ1Vm7SoHFr8OXjyAuGAXalGDKqbxFT18oi/z+oZLIRFkpeNor1" crossorigin="anonymous"></script>
<script src="https://www.gstatic.com/firebasejs/\#(ZooxConfig.firebaseSDKVersion)/firebase-auth-compat.js" integrity="sha384-I1LYojsZ5RM1cOda44Z2h42Qa6YfsQ1XkXxREnhp4ueYBR/4d1pG1K+NZM537Vsj" crossorigin="anonymous"></script>
</head>
<body>
<main>
  <div class="mark">ZOOX</div>
  <h1 id="title">Connect your Zoox account</h1>
  <p class="lede" id="lede">Use the phone number on your Zoox account. Zoox will text you a one-time verification code.</p>
  <section id="phone-step">
    <label for="phone">PHONE NUMBER</label>
    <div class="row">
      <input id="cc" type="tel" inputmode="numeric" value="+1" aria-label="Country code">
      <input id="phone" type="tel" autocomplete="tel" placeholder="(702) 555-0134">
    </div>
    <p class="hint">US numbers just need the 10 digits.</p>
    <div id="recaptcha"></div>
    <button id="send" disabled>Send verification code</button>
  </section>
  <section id="code-step" hidden>
    <label for="code">VERIFICATION CODE</label>
    <input id="code" type="tel" inputmode="numeric" autocomplete="one-time-code" placeholder="000000" maxlength="6">
    <button id="verify">Verify and connect</button>
    <button id="restart" class="ghost" type="button">Use a different number</button>
  </section>
  <p id="status">Loading secure sign-in…</p>
  <p class="legal">Standard SMS rates may apply. Your code and tokens stay on this device.</p>
</main>
<script>
(function () {
  var statusEl = document.getElementById('status');
  var send = function (payload) {
    var h = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.zoox; if (h) h.postMessage(JSON.stringify(payload));
  };
  var messageOf = function (error) {
    if (error && error.code === 'auth/invalid-verification-code') return "That code didn't work. Check it and try again.";
    if (error && error.code === 'auth/code-expired') return 'That code expired. Use a different number below to request a new one.';
    if (error && error.code === 'auth/too-many-requests') return 'Too many attempts. Wait a bit and try again.';
    if (error && error.code === 'auth/captcha-check-failed') return 'The security check failed. Complete it again.';
    if (error && error.code === 'auth/invalid-phone-number') return 'That phone number looks invalid. Include the country code.';
    if (error && error.code === 'auth/quota-exceeded') return 'Zoox has sent too many codes right now. Try again later.';
    if (error && error.code === 'auth/unauthorized-domain') return 'Zoox sign-in rejected this app (unauthorized domain). Zoox may have changed its sign-in rules.';
    if (error && error.code === 'auth/network-request-failed') return 'Network error. Check your connection and try again.';
    return error && error.message ? String(error.message).replace(/^Firebase:\s*/, '') : 'Zoox sign-in could not be completed.';
  };
  var showError = function (error) {
    statusEl.textContent = typeof error === 'string' ? error : messageOf(error);
    statusEl.className = 'error';
  };
  var fail = function (error) { showError(error); send({ type: 'error', message: messageOf(error) }); };

  try {
    if (typeof firebase === 'undefined') throw new Error('Could not load the sign-in library. Check your connection.');
    firebase.initializeApp(\#(config));
    var auth = firebase.auth();
    auth.useDeviceLanguage();
    var captchaWidgetId = null;
    var setSendEnabled = function (on) { var b = document.getElementById('send'); if (b) b.disabled = !on; };
    var resetCaptcha = function () {
      setSendEnabled(false);
      if (window.grecaptcha && captchaWidgetId !== null) { try { grecaptcha.reset(captchaWidgetId); } catch (_) {} }
    };
    var verifier = new firebase.auth.RecaptchaVerifier('recaptcha', {
      size: 'normal',
      callback: function () {
        // The user passed the check: Firebase will accept the next sign-in request.
        setSendEnabled(true);
        statusEl.className = '';
        statusEl.textContent = 'Check complete. Tap "Send verification code".';
      },
      'expired-callback': function () {
        setSendEnabled(false);
        showError('The check expired. Complete it again.');
      },
      'error-callback': function () {
        setSendEnabled(false);
        showError('The check could not be completed. Check your connection and try again.');
      }
    });
    var captchaRendered = false;
    setTimeout(function () {
      if (!captchaRendered) fail('The security check did not load. Check your connection, then tap Try again.');
    }, 20000);
    verifier.render().then(function (widgetId) {
      captchaWidgetId = widgetId;
      captchaRendered = true;
      var cc = document.getElementById('cc');
      var phone = document.getElementById('phone');
      var sendButton = document.getElementById('send');
      var phoneStep = document.getElementById('phone-step');
      var codeStep = document.getElementById('code-step');
      var codeInput = document.getElementById('code');
      var verifyButton = document.getElementById('verify');
      var restartButton = document.getElementById('restart');
      var title = document.getElementById('title');
      var lede = document.getElementById('lede');
      var digitsOnly = function (s) { return s.replace(/\D/g, ''); };
      var formatUS = function (d) {
        if (d.length <= 3) return d;
        if (d.length <= 6) return '(' + d.slice(0, 3) + ') ' + d.slice(3);
        return '(' + d.slice(0, 3) + ') ' + d.slice(3, 6) + '-' + d.slice(6, 10);
      };
      cc.addEventListener('input', function () { cc.value = '+' + digitsOnly(cc.value).slice(0, 3); });
      phone.addEventListener('input', function () {
        var d = digitsOnly(phone.value);
        if (phone.value.indexOf('+') === 0 && d.length === 11 && d.charAt(0) === '1') { cc.value = '+1'; d = d.slice(1); }
        if (cc.value === '+1') {
          if (d.length === 11 && d.charAt(0) === '1') d = d.slice(1);
          phone.value = formatUS(d.slice(0, 10));
        } else {
          phone.value = d.slice(0, 14);
        }
      });
      // Stay disabled until the reCAPTCHA callback above fires.
      sendButton.disabled = true;
      statusEl.textContent = 'Complete the security check above, then request your code.';

      sendButton.onclick = function () {
        var national = digitsOnly(phone.value);
        if (cc.value === '+1' && national.length !== 10) { showError('Enter your 10-digit US phone number.'); return; }
        var number = cc.value + national;
        if (!/^\+[1-9]\d{7,14}$/.test(number)) { showError('Enter your full phone number.'); return; }
        sendButton.disabled = true;
        statusEl.className = '';
        statusEl.textContent = 'Sending verification code…';
        auth.signInWithPhoneNumber(number, verifier).then(function (confirmation) {
          window.__confirmation = confirmation;
          window.__phone = number;
          phoneStep.hidden = true;
          codeStep.hidden = false;
          title.textContent = 'Enter your code';
          lede.textContent = 'We texted a 6-digit code to ' + number + '.';
          statusEl.className = '';
          statusEl.textContent = '';
          codeInput.focus();
        }).catch(function (error) {
          showError(error);
          // A reCAPTCHA result can only be used once, so the user must pass the check again.
          resetCaptcha();
        });
      };

      var runVerify = function () {
        var code = codeInput.value.trim();
        if (!window.__confirmation || !/^\d{6}$/.test(code)) { showError('Enter the six-digit verification code.'); return; }
        verifyButton.disabled = true;
        statusEl.className = '';
        statusEl.textContent = 'Connecting…';
        window.__confirmation.confirm(code).then(function (result) {
          var user = result.user;
          return user.getIdTokenResult().then(function (t) {
            send({
              type: 'success',
              accessToken: t.token,
              refreshToken: user.refreshToken,
              expiresAt: Date.parse(t.expirationTime),
              phoneNumber: window.__phone || null
            });
          });
        }).catch(function (error) {
          verifyButton.disabled = false;
          showError(error);
        });
      };
      verifyButton.onclick = runVerify;
      codeInput.addEventListener('input', function () {
        codeInput.value = digitsOnly(codeInput.value).slice(0, 6);
        if (codeInput.value.length === 6) runVerify();
      });
      restartButton.onclick = function () {
        window.__confirmation = null;
        codeStep.hidden = true;
        phoneStep.hidden = false;
        codeInput.value = '';
        verifyButton.disabled = false;
        title.textContent = 'Connect your Zoox account';
        lede.textContent = 'Use the phone number on your Zoox account. Zoox will text you a one-time verification code.';
        statusEl.className = '';
        statusEl.textContent = 'Complete the security check above, then request your code.';
        resetCaptcha();
      };
    }).catch(fail);
  } catch (e) { fail(e); }
})();
</script>
</body>
</html>
"""#
    }
}
