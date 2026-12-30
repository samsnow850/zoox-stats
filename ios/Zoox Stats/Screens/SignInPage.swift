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
:root{color-scheme:light dark;--bg:#000000;--card:#22211f;--line:rgba(255,255,255,.10);--fill:rgba(255,255,255,.12);
--text:#f5f5f5;--dim:#a09c96;--mute:#8a8680;--mint:#8bdbc3;--coral:#ff7a75;--glow:transparent;
--ring:rgba(139,219,195,.6);--ring2:rgba(139,219,195,.12);--ph:#6e6b67;--btn:#f5f5f5;--btntext:#000000;--distext:#7d7a76}
@media (prefers-color-scheme: light){:root{--bg:#cfe8e1;--card:#eef7f4;--line:rgba(0,0,0,.09);--fill:rgba(0,0,0,.05);
--text:#121415;--dim:#545d5d;--mute:#5f6e6a;--mint:#00704f;--coral:#d8433e;--glow:rgba(11,154,112,.10);
--ring:rgba(11,154,112,.55);--ring2:rgba(11,154,112,.12);--ph:#b3b9b9;--btn:#121415;--btntext:#ffffff;--distext:#9aa1a1}}
html,body{margin:0;min-height:100%;background:var(--bg);color:var(--text);font-family:-apple-system,BlinkMacSystemFont,sans-serif;-webkit-font-smoothing:antialiased;-webkit-tap-highlight-color:transparent}
body{background:radial-gradient(120% 60% at 50% -10%,var(--glow),transparent 60%),var(--bg)}
*{box-sizing:border-box}
main{max-width:480px;margin:auto;padding:22px 20px 32px}
.top{display:flex;align-items:center;justify-content:space-between}
.mark{display:inline-flex;align-items:center;gap:8px;color:var(--mint);font-size:12px;font-weight:800;letter-spacing:3.5px}
.mark i{width:22px;height:22px;border-radius:7px;background:var(--mint);display:inline-block;position:relative}
.mark i:after{content:"";position:absolute;inset:6px;border-radius:50%;background:var(--bg)}
.steps{display:flex;gap:6px}
.steps span{width:22px;height:4px;border-radius:2px;background:var(--fill);transition:background .3s}
.steps .s1{background:var(--mint)}
main:has(#code-step:not([hidden])) .steps .s2{background:var(--mint)}
h1{font-size:32px;line-height:1.08;letter-spacing:-.6px;font-weight:800;margin:26px 0 10px}
.lede{color:var(--dim);font-size:16px;line-height:1.45;margin:0}
label{display:block;margin:28px 0 10px;color:var(--mute);font-size:11px;font-weight:700;letter-spacing:1.4px;text-transform:uppercase}
.field{display:flex;align-items:center;height:60px;border-radius:18px;background:var(--card);border:1px solid var(--line);transition:border-color .2s,box-shadow .2s}
.field:focus-within{border-color:var(--ring);box-shadow:0 0 0 4px var(--ring2)}
input{border:0;outline:0;background:transparent;color:var(--text);font-size:19px;font-weight:500;height:100%;padding:0 16px;font-family:inherit}
input::placeholder{color:var(--ph)}
#cc{width:72px;flex-shrink:0;text-align:center;padding:0 4px;border-right:1px solid var(--line);color:var(--dim)}
#phone{flex:1;min-width:0}
.hint{color:var(--mute);font-size:13px;line-height:1.4;margin:10px 4px 0}
#code{width:100%;letter-spacing:14px;text-align:center;font-size:30px;font-weight:700;font-variant-numeric:tabular-nums;padding:0 0 0 14px}
.check{margin-top:22px;padding:14px;border-radius:18px;background:var(--card);border:1px solid var(--line);display:flex;justify-content:center;overflow:hidden}
#recaptcha{min-height:78px}
button{width:100%;height:56px;margin-top:18px;border:0;border-radius:18px;background:var(--btn);color:var(--btntext);font-size:17px;font-weight:700;font-family:inherit;transition:transform .15s,background .25s,color .25s}
button:active{transform:scale(.98)}
button:disabled{background:var(--fill);color:var(--distext)}
button.ghost{background:transparent;color:var(--dim);border:1px solid var(--line);font-weight:600;margin-top:10px}
#status{margin:18px 0 0;padding:12px 14px;border-radius:14px;background:var(--fill);color:var(--dim);font-size:14px;line-height:1.4}
#status:empty{display:none}
#status.error{background:rgba(255,107,102,.14);color:var(--coral)}
.legal{color:var(--mute);font-size:12px;line-height:1.45;margin:22px 4px 0;text-align:center}
</style>
<script src="https://www.gstatic.com/firebasejs/\#(ZooxConfig.firebaseSDKVersion)/firebase-app-compat.js" integrity="sha384-ZaR6mWzmJtrRibZ1Vm7SoHFr8OXjyAuGAXalGDKqbxFT18oi/z+oZLIRFkpeNor1" crossorigin="anonymous"></script>
<script src="https://www.gstatic.com/firebasejs/\#(ZooxConfig.firebaseSDKVersion)/firebase-auth-compat.js" integrity="sha384-I1LYojsZ5RM1cOda44Z2h42Qa6YfsQ1XkXxREnhp4ueYBR/4d1pG1K+NZM537Vsj" crossorigin="anonymous"></script>
</head>
<body>
<main>
  <div class="top"><div class="mark"><i></i>ZOOX</div><div class="steps" aria-hidden="true"><span class="s1"></span><span class="s2"></span></div></div>
  <h1 id="title">Connect your Zoox account</h1>
  <p class="lede" id="lede">Use the phone number on your Zoox account. Zoox will text you a one-time verification code.</p>
  <section id="phone-step">
    <label for="phone">PHONE NUMBER</label>
    <div class="field">
      <input id="cc" type="tel" inputmode="numeric" value="+1" aria-label="Country code">
      <input id="phone" type="tel" autocomplete="tel" placeholder="(702) 555-0134">
    </div>
    <p class="hint">US numbers just need the 10 digits.</p>
    <div class="check"><div id="recaptcha"></div></div>
    <button id="send" disabled>Send verification code</button>
  </section>
  <section id="code-step" hidden>
    <label for="code">VERIFICATION CODE</label>
    <div class="field"><input id="code" type="tel" inputmode="numeric" autocomplete="one-time-code" placeholder="••••••" maxlength="6"></div>
    <button id="verify">Verify and connect</button>
    <button id="restart" class="ghost" type="button">Use a different number</button>
  </section>
  <p id="status">Loading secure sign-in…</p>
  <p class="legal">Standard SMS rates may apply. This page talks only to Zoox's own sign-in service, and your code and session stay on this phone.</p>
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
      theme: window.matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light',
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
