/**
 * Browser-specific ZEGOCLOUD Call Kit. The Flutter prebuilt Call Kit used by
 * Android/iOS does NOT support Flutter Web. Never call native Flutter ZEGO
 * plugin methods from here.
 *
 * Only the Supabase Edge Function 'zego-call' supplies a signed Token04.
 * This script never receives or contains ZEGO_SERVER_SECRET.
 *
 * IMPORTANT: Canary/testing only until web↔web and web↔Android invitation
 * interoperability has been verified using two different user accounts.
 */
(function () {
  'use strict';
  const ZIM_URL =
      'https://unpkg.com/zego-zim-web@2.16.0/index.js';
  const CALL_KIT_URL =
      'https://unpkg.com/@zegocloud/zego-uikit-prebuilt@2.14.1/zego-uikit-prebuilt.js';
  let ready;
  let kit = null;
  let currentID = '';
  let currentToken = '';
  let currentName = '';
  let currentAppID = 0;
  let sessionStartedAt = 0;
  let pendingInit;
  let peerName = 'Contacto de Express';
  let phoneView = null;
  let callClock = null;
  let callStartedAt = 0;

  // Presentation only. The ZEGO room keeps ownership of the microphone,
  // hang-up control, audio transport and call invitation state.
  function removePhoneView() {
    if (callClock !== null) {
      clearInterval(callClock);
      callClock = null;
    }
    if (phoneView) phoneView.remove();
    phoneView = null;
    callStartedAt = 0;
  }

  // Spanish notice over the kit's own (English) ringing screen. It never
  // intercepts taps, so Accept / Decline / Cancel keep working.
  let ringBanner = null;
  let ringTimer = null;
  function hideRingBanner() {
    if (ringTimer !== null) { clearTimeout(ringTimer); ringTimer = null; }
    if (ringBanner) ringBanner.remove();
    ringBanner = null;
  }
  function showRingBanner(text, buttonLabel) {
    hideRingBanner();
    const el = document.createElement('div');
    el.setAttribute('role', 'status');
    if (el.style) el.style.cssText = 'position:fixed;left:50%;transform:translateX(-50%);' +
        'bottom:calc(env(safe-area-inset-bottom,0px) + 130px);max-width:88vw;' +
        'z-index:2147483647;pointer-events:none;text-align:center;' +
        'padding:12px 18px;border-radius:14px;background:#0b1f3a;color:#fff;' +
        'font:600 16px system-ui,sans-serif;box-shadow:0 6px 24px rgba(0,0,0,.4)';
    el.textContent = text;
    if (buttonLabel && el.appendChild) {
      const btn = document.createElement('button');
      btn.textContent = buttonLabel;
      if (btn.style) btn.style.cssText = 'display:block;margin:12px auto 0;' +
          'pointer-events:auto;border:0;border-radius:999px;padding:12px 28px;' +
          'background:#dc2626;color:#fff;font:700 16px system-ui,sans-serif';
      if (btn.addEventListener) btn.addEventListener('click', () => endCall());
      el.appendChild(btn);
    }
    document.body.appendChild(el);
    ringBanner = el;
    if (typeof setTimeout === 'function') {
      ringTimer = setTimeout(hideRingBanner, 70000);
    }
  }

  // Own hang-up that does not depend on the kit's buttons, which stop
  // responding after a media-server disconnect. Tears the kit down and
  // signs back in so this browser can still receive calls.
  async function endCall() {
    const recovery = {id: currentID, name: currentName,
        appID: currentAppID, token: currentToken};
    hideRingBanner();
    forgetKit();
    if (recovery.id && recovery.token) {
      try {
        await initialize(recovery.appID, recovery.token, recovery.id,
            recovery.name);
      } catch (_) {}
    }
  }

  // The Zego web SDK pops up blocking alert() boxes with raw debug text
  // ("disconnect, error=...", "state error", "connect not establish"...).
  // They freeze the call screen and scare the user while the SDK reconnects
  // by itself, so swallow them (kept in the console for diagnosis).
  if (typeof window.alert === 'function') {
    window.alert = function (message) {
      try { console.warn('[express-voice]', message); } catch (_) {}
    };
  }

  // The kit only ships English (and Chinese) texts: translate them.
  const TEXTS = {
    'Calling…': 'Llamando…', 'Calling...': 'Llamando…',
    'Incoming call...': 'Llamada entrante…',
    'Decline': 'Rechazar', 'Accept': 'Aceptar', 'End call': 'Colgar',
    'Microphone ON': 'Micrófono activado', 'Microphone OFF': 'Micrófono apagado',
    'Speaker ON': 'Altavoz activado', 'Speaker OFF': 'Altavoz apagado',
    'Settings': 'Ajustes', 'Cancelled invitation': 'Llamada cancelada',
    'The call has been canceled.': 'La llamada fue cancelada.',
  };
  function translateText(value) {
    const raw = String(value);
    const text = raw.trim();
    if (!text) return raw;
    if (Object.prototype.hasOwnProperty.call(TEXTS, text)) {
      return raw.replace(text, TEXTS[text]);
    }
    if (/^Incoming (\w+ )?(voice |video )?call\.\.\.$/.test(text)) {
      return raw.replace(text, 'Llamada de voz entrante…');
    }
    return raw;
  }
  function translateTree(root) {
    if (!root) return;
    if (root.nodeType === 3) {
      const next = translateText(root.nodeValue);
      if (next !== root.nodeValue) root.nodeValue = next;
      return;
    }
    if (root.nodeType !== 1 || !document.createTreeWalker) return;
    const walker = document.createTreeWalker(root, 4);
    let node;
    while ((node = walker.nextNode())) {
      const next = translateText(node.nodeValue);
      if (next !== node.nodeValue) node.nodeValue = next;
    }
  }
  if (typeof MutationObserver === 'function' && document.body !== undefined) {
    const start = () => {
      if (!document.body) return;
      new MutationObserver((records) => {
        for (const record of records) {
          if (record.type === 'characterData') translateTree(record.target);
          for (const added of record.addedNodes) translateTree(added);
        }
      }).observe(document.body, {
        childList: true, subtree: true, characterData: true});
    };
    if (document.body) start();
    else document.addEventListener('DOMContentLoaded', start);
  }

  function updatePhoneStatus(connected) {
    if (!phoneView) return;
    const status = phoneView.querySelector('.express-phone-status');
    if (status) status.textContent = connected
        ? 'En llamada' : 'Conectando audio…';
  }

  function displayPhoneView() {
    hideRingBanner();
    removePhoneView();
    if (!document.getElementById('express-phone-call-style')) {
      const style = document.createElement('style');
      style.id = 'express-phone-call-style';
      style.textContent = `
        .express-phone-view {
          position: fixed; inset: 0 0 120px; z-index: 2147483000;
          pointer-events: none; box-sizing: border-box;
          background: #171820;
          display: flex; flex-direction: column; align-items: center;
          justify-content: center;
          padding: 26px 20px 0;
          color: #fff; text-align: center; font-family: inherit;
        }
        .express-phone-label {
          font-size: 12px; font-weight: 800; letter-spacing: 2px;
          text-transform: uppercase; color: #93bafa;
          margin-bottom: 30px;
        }
        .express-phone-avatar {
          height: 116px; width: 116px; border-radius: 50%;
          background: linear-gradient(145deg,#2563eb,#0a338a);
          border: 4px solid rgba(255,255,255,.12);
          display: grid; place-items: center;
          font-size: 48px; font-weight: 800;
          box-shadow: 0 14px 42px rgba(0,0,0,.35);
        }
        .express-phone-peer {
          font-size: clamp(21px,5.2vw,30px); font-weight: 800;
          margin-top: 24px; max-width: min(90vw,400px);
          overflow: hidden; text-overflow: ellipsis; white-space: nowrap;
        }
        .express-phone-status {
          font-size: 15px; color: #b9c7de; margin-top: 10px;
        }
        .express-phone-hangup {
          pointer-events: auto; margin-top: 22px; border: 0;
          border-radius: 999px; padding: 12px 34px; background: #dc2626;
          color: #fff; font: 700 16px system-ui, sans-serif;
        }
        .express-phone-duration {
          font-size: 20px; letter-spacing: 2px;
          font-variant-numeric: tabular-nums; margin-top: 10px;
        }
        @media (max-height: 580px) {
          .express-phone-view { bottom: 92px; padding-bottom: 0; }
          .express-phone-label { margin-bottom: 12px; }
          .express-phone-avatar { height: 78px; width: 78px; font-size: 32px; }
          .express-phone-peer { margin-top: 10px; }
        }
      `;
      document.head.appendChild(style);
    }
    const view = document.createElement('div');
    view.className = 'express-phone-view';
    view.setAttribute('aria-hidden', 'true');
    view.innerHTML = `
      <div class="express-phone-label">Express · Llamada de voz</div>
      <div class="express-phone-avatar"></div>
      <div class="express-phone-peer"></div>
      <div class="express-phone-status">Conectando audio…</div>
      <div class="express-phone-duration">00:00</div>
      <button type="button" class="express-phone-hangup">Colgar</button>
    `;
    const hangup = view.querySelector('.express-phone-hangup');
    if (hangup && hangup.addEventListener) {
      hangup.addEventListener('click', () => endCall());
    }
    const name = (peerName || 'Contacto de Express').trim();
    view.querySelector('.express-phone-peer').textContent = name;
    view.querySelector('.express-phone-avatar').textContent =
        name.slice(0, 1).toLocaleUpperCase() || 'E';
    document.body.appendChild(view);
    phoneView = view;
    callStartedAt = Date.now();
    callClock = setInterval(() => {
      if (!phoneView) return;
      const elapsed = Math.max(0, Math.floor((Date.now() - callStartedAt) / 1000));
      const minutes = String(Math.floor(elapsed / 60)).padStart(2, '0');
      const seconds = String(elapsed % 60).padStart(2, '0');
      const label = phoneView.querySelector('.express-phone-duration');
      if (label) label.textContent = minutes + ':' + seconds;
    }, 1000);
  }
  // Token04 from the server lasts six hours. Never tear down a healthy
  // signaling session just because prepare() issued a different token.
  const SESSION_REFRESH_MS = 5 * 60 * 60 * 1000;
  const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

  function loadScript(url, globalName) {
    if (window[globalName]) return Promise.resolve();
    return new Promise((resolve, reject) => {
      const script = document.createElement('script');
      script.src = url;
      script.async = true;
      script.crossOrigin = 'anonymous';
      script.onload = () => window[globalName]
          ? resolve()
          : reject(new Error('voice_sdk_missing_' + globalName));
      script.onerror = () => reject(new Error('voice_sdk_load_failed'));
      document.head.appendChild(script);
    });
  }

  function loadWebKit() {
    if (!ready) {
      ready = (async () => {
        await loadScript(ZIM_URL, 'ZIM');
        await loadScript(CALL_KIT_URL, 'ZegoUIKitPrebuilt');
      })().catch((error) => {
        ready = null; // Allow a retry after transient CDN/network failure.
        throw error;
      });
    }
    return ready;
  }

  function forgetKit() {
    removePhoneView();
    if (kit) {
      try { kit.destroy(); } catch (_) {}
    }
    kit = null;
    currentID = '';
    currentToken = '';
    currentName = '';
    currentAppID = 0;
    sessionStartedAt = 0;
  }

  async function initialize(appID, token, userID, userName) {
    if (!Number.isInteger(Number(appID)) ||
        Number(appID) <= 0 || !token || !userID) {
      throw new Error('voice_session_invalid');
    }
    const sameSession = () => kit && currentID === userID &&
        currentAppID === Number(appID) &&
        Date.now() - sessionStartedAt < SESSION_REFRESH_MS;
    if (sameSession()) {
      currentToken = token; // Fresh token retained for recovery, not re-login.
      return true;
    }
    if (pendingInit) await pendingInit;
    if (sameSession()) {
      currentToken = token;
      return true;
    }
    pendingInit = (async () => {
      await loadWebKit();
      forgetKit();
      const ctor = window.ZegoUIKitPrebuilt;
      // Official production auth: signed Token04 from the existing Edge
      // Function. A test token/ServerSecret in JavaScript is forbidden.
      const kitToken = ctor.generateKitTokenForProduction(
          Number(appID), token, null, userID, userName || 'Express');
      const instance = ctor.create(kitToken);
      instance.addPlugins({ZIM: window.ZIM});
      // Official Web Call Kit setting for invitations to Android/iOS when
      // the recipient app is backgrounded or closed. Delivery still requires
      // the native push provider configuration and physical-device E2E tests.
      instance.setCallInvitationConfig({
        enableNotifyWhenAppRunningInBackgroundOrQuit: true,
        // Called for BOTH incoming and outgoing invitations, immediately
        // before joining the ZEGO room. InvitationTypeVoiceCall by itself
        // does not disable the default video-conference-style room screen.
        onSetRoomConfigBeforeJoining: (callType) => ({
          turnOnCameraWhenJoining: false,
          turnOnMicrophoneWhenJoining: true,
          showMyCameraToggleButton: false,
          showMyMicrophoneToggleButton: true,
          showAudioVideoSettingsButton: false,
          showScreenSharingButton: false,
          showLayoutButton: false,
          showPinButton: false,
          showRoomDetailsButton: false,
          showTextChat: false,
          showUserList: false,
          showNonVideoUser: false,
          showOnlyAudioUser: false,
          showRoomTimer: false,
          autoHideFooter: false,
          showLeavingView: false,
          onJoinRoom: () => displayPhoneView(),
          onUserJoin: () => updatePhoneStatus(true),
          onLeaveRoom: () => removePhoneView(),
        }),
        onIncomingCallReceived: (callID, caller) => {
          peerName = caller && caller.userName
              ? caller.userName : 'Contacto de Express';
          showRingBanner(peerName + ' te está llamando', 'Rechazar');
        },
        onIncomingCallCanceled: () => hideRingBanner(),
        onIncomingCallTimeout: () => hideRingBanner(),
        onOutgoingCallAccepted: () => hideRingBanner(),
        onOutgoingCallDeclined: () => hideRingBanner(),
        onOutgoingCallRejectedCauseBusy: () => hideRingBanner(),
        onOutgoingCallTimeout: () => hideRingBanner(),
        onCallInvitationEnded: () => { hideRingBanner(); removePhoneView(); },
      });
      kit = instance;
      currentID = userID;
      currentToken = token;
      currentName = userName;
      currentAppID = Number(appID);
      sessionStartedAt = Date.now();
      return true;
    })();
    try { return await pendingInit; }
    finally { pendingInit = null; }
  }

  async function send(callID, peerUserID, peerUserName, timeout, resourceID) {
    if (pendingInit) await pendingInit;
    if (!kit) throw new Error('voice_web_not_ready');
    if (!callID || !peerUserID || peerUserID === currentID) {
      throw new Error('voice_invalid_peer');
    }
    peerName = peerUserName || 'Contacto de Express';
    const api = window.ZegoUIKitPrebuilt;
    const options = {
      callees: [{userID: peerUserID, userName: peerUserName || 'Express'}],
      callType: api.InvitationTypeVoiceCall,
      timeout: Math.min(60, Math.max(1, Number(timeout) || 30)),
      // Explicit room ID supplied by our authorized Zego Edge Function.
      roomID: callID,
      data: JSON.stringify({app: 'express', type: 'private_trip_voice'}),
    };
    if (resourceID) {
      options.notificationConfig = {
        resourcesID: resourceID,
        title: 'Llamada de Express',
        message: 'Tienes una llamada de tu viaje',
      };
    }
    // The ZIM plug-in logs in asynchronously. A 6000121 failure means the
    // invocation never left this device; retry only this specific case.
    function wasSignedOut(error) {
      const detail = String(error?.code ?? '') + ' ' +
          String(error?.message ?? '') + ' ' + String(error);
      return detail.includes('6000121') ||
          detail.includes('User is not logged in');
    }
    async function sendOnce() {
      showRingBanner('Llamando… esperando que conteste ' + peerName,
          'Cancelar llamada');
      let result;
      try {
        result = await kit.sendCallInvitation(options);
      } catch (error) {
        if (!wasSignedOut(error)) hideRingBanner();
        throw error;
      }
      if (result && Array.isArray(result.errorInvitees) &&
          result.errorInvitees.length > 0) {
        hideRingBanner();
        throw new Error('voice_peer_unavailable');
      }
    }
    for (const delay of [0, 700, 1200, 1800]) {
      if (delay) await sleep(delay);
      try {
        await sendOnce();
        return true;
      } catch (error) {
        if (!wasSignedOut(error)) throw error;
      }
    }
    // Recover a truly stale ZIM login only after bounded sign-in retries.
    // Reuse the latest signed server token and never create a new identity.
    const recovery = {id: currentID, name: currentName,
        appID: currentAppID, token: currentToken};
    forgetKit();
    await initialize(recovery.appID, recovery.token, recovery.id, recovery.name);
    await sleep(1000);
    try {
      await sendOnce();
      return true;
    } catch (error) {
      hideRingBanner();
      if (wasSignedOut(error)) throw new Error('voice_zim_not_connected');
      throw error;
    }
  }

  window.expressWebVoiceInit = initialize;
  window.expressWebVoiceSend = send;
  window.expressWebVoiceRelease = () => {
    forgetKit();
    return true;
  };
})();
