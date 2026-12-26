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
  let peerName = 'Contacto de Express'; // GENERIC_PEER (declared below)
  let phoneView = null;
  let callClock = null;
  let callStartedAt = 0;

  // Presentation only. The ZEGO room keeps ownership of the microphone,
  // hang-up control, audio transport and call invitation state.
  function removePhoneView(keepScreenState) {
    if (!keepScreenState) { resetOwnScreen(); stopEndPoll(); }
    if (callClock !== null) {
      clearInterval(callClock);
      callClock = null;
    }
    if (phoneView) phoneView.remove();
    phoneView = null;
    callStartedAt = 0;
    hideCallScreen();
  }

  // Spanish notice over the kit's own (English) ringing screen. It never
  // intercepts taps, so Accept / Decline / Cancel keep working.
  let ringBanner = null;
  let ringTimer = null;
  function hideRingBanner() {
    if (ringTimer !== null) { clearTimeout(ringTimer); ringTimer = null; }
    if (ringBanner) ringBanner.remove();
    ringBanner = null;
    hideCallScreen();
  }
  function showRingBanner(text, buttonLabel) {
    hideRingBanner();
    const el = document.createElement('div');
    el.setAttribute('role', 'status');
    if (el.style) el.style.cssText = 'position:fixed;left:50%;transform:translateX(-50%);' +
        'bottom:calc(env(safe-area-inset-bottom,0px) + 150px);max-width:88vw;' +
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

  // ---------------------------------------------------------------------
  // Express call screen ("Noche" design), drawn OVER the kit's own UI.
  // The kit keeps the audio, the signalling and the room; this layer only
  // paints and sends orders. If anything about it fails, it is removed and
  // the kit's own screen is simply left visible (fallback).
  // ---------------------------------------------------------------------
  const GENERIC_PEER = 'Contacto de Express';
  const GENERIC_NAMES = ['', 'express', 'usuario express',
    'un contacto de express', 'contacto de express'];
  const CALL_SCREEN_ID = 'express-call-screen';
  const CALL_SCREEN_STYLE_ID = 'express-call-screen-style';
  const ICONS = {
    call: 'M6.62 10.79c1.44 2.83 3.76 5.14 6.59 6.59l2.2-2.2c.27-.27.67-.36 1.02-.24 1.12.37 2.33.57 3.57.57.55 0 1 .45 1 1V20c0 .55-.45 1-1 1-9.39 0-17-7.61-17-17 0-.55.45-1 1-1h3.5c.55 0 1 .45 1 1 0 1.25.2 2.45.57 3.57.11.35.03.74-.25 1.02l-2.2 2.2z',
    end: 'M12 9c-1.6 0-3.15.25-4.6.72v3.1c0 .39-.23.74-.56.9-.98.49-1.87 1.12-2.66 1.85-.18.18-.43.28-.7.28-.28 0-.53-.11-.71-.29L.29 13.08c-.18-.17-.29-.42-.29-.7 0-.28.11-.53.29-.71C3.34 8.78 7.46 7 12 7s8.66 1.78 11.71 4.67c.18.18.29.43.29.71 0 .28-.11.53-.29.71l-2.48 2.48c-.18.18-.43.29-.71.29-.27 0-.52-.11-.7-.28-.79-.73-1.68-1.36-2.66-1.85-.33-.16-.56-.51-.56-.9v-3.1C15.15 9.25 13.6 9 12 9z',
    mic: 'M12 14c1.66 0 2.99-1.34 2.99-3L15 5c0-1.66-1.34-3-3-3S9 3.34 9 5v6c0 1.66 1.34 3 3 3zm5.3-3c0 3-2.54 5.1-5.3 5.1S6.7 14 6.7 11H5c0 3.41 2.72 6.23 6 6.72V21h2v-3.28c3.28-.48 6-3.3 6-6.72h-1.7z',
    micOff: 'M19 11h-1.7c0 .74-.16 1.43-.43 2.05l1.23 1.23c.56-.98.9-2.09.9-3.28zm-4.02.17c0-.06.02-.11.02-.17V5c0-1.66-1.34-3-3-3S9 3.34 9 5v.18l5.98 5.99zM4.27 3L3 4.27l6.01 6.01V11c0 1.66 1.33 3 2.99 3 .22 0 .44-.03.65-.08l1.66 1.66c-.71.33-1.5.52-2.31.52-2.76 0-5.3-2.1-5.3-5.1H5c0 3.41 2.72 6.23 6 6.72V21h2v-3.28c.91-.13 1.77-.45 2.54-.9L19.73 21 21 19.73 4.27 3z',
    speaker: 'M3 9v6h4l5 5V4L7 9H3zm13.5 3A4.5 4.5 0 0 0 14 8v8a4.47 4.47 0 0 0 2.5-4zM14 3.23v2.06c2.89.86 5 3.54 5 6.71s-2.11 5.85-5 6.71v2.06c4.01-.91 7-4.49 7-8.77s-2.99-7.86-7-8.77z',
  };
  let speakerOn = false;
  let speakerDeviceId = '';
  let callScreen = null;
  let callPhase = '';
  let callConnected = false;
  let callScreenTimer = null;
  let ownScreenSuppressed = false;
  let micMuted = false;
  let micNote = '';
  // True from a network cut during an active call until audio is back.
  let callReconnecting = false;
  let reconnectTimer = null;
  // Safety net for hang-ups: the server knows when either side ended the call
  // (both report it), so an active call asks it every few seconds.
  let endPollTimer = null;
  let endPollBusy = false;
  let endPollStartedAt = 0;
  let lastCallID = '';
  // Outgoing call that nobody answered yet: the kit's own cancel function.
  // Its waiting page has no "Cancel call" button to press, so tearing the kit
  // down left that page open and the user had to hang up twice.
  let invitationConfig = null;
  let cancelOutgoing = null;
  let cancelRequested = false;
  const peerConnections = [];
  // Otro proveedor (Stream) que usa esta misma pantalla. Mientras está puesto,
  // los toques van a él y no al kit de ZEGO.
  let callEngine = null;

  function usableName(value) {
    const text = String(value == null ? '' : value).trim();
    return text && !GENERIC_NAMES.includes(text.toLowerCase()) ? text : '';
  }

  // The caller's name comes from OUR data (sent inside the invitation) and
  // only then from what the kit reports.
  function resolveCallerName(caller, data) {
    let parsed = null;
    try { parsed = typeof data === 'string' ? JSON.parse(data) : data; }
    catch (_) { parsed = null; }
    return usableName(parsed && parsed.callerName) ||
        usableName(caller && caller.userName) || GENERIC_PEER;
  }

  // Remember every RTCPeerConnection so "Silenciar" can switch off the
  // outgoing audio track without relying on the kit's own (hashed) DOM.
  function trackPeerConnections() {
    try {
      const Native = window.RTCPeerConnection;
      if (typeof Native !== 'function' || Native.__expressTracked) return;
      const Tracked = function (...args) {
        const pc = new Native(...args);
        peerConnections.push(pc);
        return pc;
      };
      Tracked.prototype = Native.prototype;
      Object.setPrototypeOf(Tracked, Native);
      Tracked.__expressTracked = true;
      window.RTCPeerConnection = Tracked;
    } catch (_) {}
  }
  trackPeerConnections();

  function applyMicMute(muted) {
    let found = 0;
    for (let i = peerConnections.length - 1; i >= 0; i--) {
      const pc = peerConnections[i];
      if (pc.connectionState === 'closed') { peerConnections.splice(i, 1); continue; }
      let senders = [];
      try { senders = pc.getSenders(); } catch (_) {}
      for (const sender of senders) {
        if (sender.track && sender.track.kind === 'audio') {
          sender.track.enabled = !muted;
          found++;
        }
      }
    }
    return found > 0;
  }

  // "Altavoz" only exists where the browser lets us pick the audio output
  // (desktop Chrome/Edge). Phones' browsers cannot, so the button is hidden.
  async function detectSpeaker() {
    speakerDeviceId = '';
    try {
      if (!window.HTMLMediaElement ||
          typeof HTMLMediaElement.prototype.setSinkId !== 'function' ||
          !navigator.mediaDevices ||
          typeof navigator.mediaDevices.enumerateDevices !== 'function') return;
      const devices = await navigator.mediaDevices.enumerateDevices();
      const found = devices.find((d) => d.kind === 'audiooutput' &&
          d.deviceId && d.deviceId !== 'default' &&
          d.deviceId !== 'communications' &&
          /speaker|altavoz|bocina|parlante/i.test(d.label || ''));
      speakerDeviceId = found ? found.deviceId : '';
    } catch (_) { speakerDeviceId = ''; }
    if (speakerDeviceId && callScreen) paintCallScreen();
  }

  async function applySpeaker(on) {
    const target = on ? speakerDeviceId : 'default';
    const els = document.querySelectorAll('audio,video');
    let ok = false;
    for (const el of els) {
      try {
        if (typeof el.setSinkId === 'function') {
          await el.setSinkId(target); ok = true;
        }
      } catch (_) {}
    }
    return ok;
  }

  function resetOwnScreen() {
    speakerOn = false;
    ownScreenSuppressed = false;
    micMuted = false;
    micNote = '';
    callConnected = false;
    setReconnecting(false);
  }

  function ensureCallScreenStyle() {
    if (document.getElementById(CALL_SCREEN_STYLE_ID)) return;
    const style = document.createElement('style');
    style.id = CALL_SCREEN_STYLE_ID;
    style.textContent = `
      .express-call-screen {
        position: fixed; inset: 0; z-index: 2147483647; box-sizing: border-box;
        display: flex; flex-direction: column; align-items: center;
        justify-content: space-between; text-align: center; color: #fff;
        padding: calc(env(safe-area-inset-top,0px) + 28px) 24px
                 calc(env(safe-area-inset-bottom,0px) + 40px);
        background: linear-gradient(180deg,#0f1a33,#0a1020);
        font-family: system-ui, -apple-system, 'Segoe UI', Roboto, sans-serif;
      }
      .express-call-screen * { box-sizing: border-box; }
      .ecs-top { font-size: 12px; font-weight: 700; letter-spacing: 2px;
        text-transform: uppercase; color: #7388b3; }
      .ecs-mid { display: flex; flex-direction: column; align-items: center;
        width: 100%; }
      .ecs-avatar { width: 132px; height: 132px; border-radius: 50%;
        background: #2358e0; display: grid; place-items: center;
        font-size: 56px; font-weight: 700;
        box-shadow: 0 0 0 10px rgba(47,107,255,.16), 0 14px 42px rgba(0,0,0,.4); }
      .ecs-name { margin-top: 28px; font-size: 26px; font-weight: 700;
        max-width: min(90vw,420px); overflow: hidden; text-overflow: ellipsis;
        white-space: nowrap; }
      .ecs-status { margin-top: 10px; font-size: 17px; color: #9fb3da; }
      .ecs-time { margin-top: 12px; font-size: 26px; letter-spacing: 2px;
        font-variant-numeric: tabular-nums; min-height: 32px; }
      .ecs-actions { display: flex; gap: 40px; align-items: flex-start;
        justify-content: center; }
      .ecs-act { display: flex; flex-direction: column; align-items: center;
        gap: 10px; background: none; border: 0; color: #fff; font: 600 14px
        system-ui, sans-serif; cursor: pointer; padding: 0; min-width: 72px; }
      .ecs-circle { width: 72px; height: 72px; border-radius: 50%; display: grid;
        place-items: center; }
      .ecs-circle svg { width: 32px; height: 32px; fill: #fff; }
      .ecs-red .ecs-circle { background: #dc2626; }
      .ecs-green .ecs-circle { background: #16a34a; }
      .ecs-soft .ecs-circle { background: rgba(255,255,255,.14); width: 64px;
        height: 64px; }
      .ecs-soft.ecs-on .ecs-circle { background: #fff; }
      .ecs-soft.ecs-on .ecs-circle svg { fill: #0f1a33; }
      .ecs-act:active .ecs-circle { transform: scale(.94); }
      .ecs-act:focus-visible { outline: 3px solid #93bafa; outline-offset: 6px;
        border-radius: 12px; }
      @media (max-height: 560px) {
        .ecs-avatar { width: 84px; height: 84px; font-size: 36px; }
        .ecs-name { margin-top: 14px; font-size: 22px; }
        .ecs-circle { width: 60px; height: 60px; }
      }
    `;
    document.head.appendChild(style);
  }

  function actionButton(act, kind, icon, label, extra) {
    return '<button type="button" class="ecs-act ecs-' + kind +
        (extra || '') + '" data-act="' + act + '"><span class="ecs-circle">' +
        '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="' + ICONS[icon] +
        '"/></svg></span><span>' + label + '</span></button>';
  }

  function paintCallScreen() {
    if (!callScreen) return;
    const phase = callPhase;
    const name = (peerName || GENERIC_PEER).trim();
    let status = 'Llamada de voz por internet';
    if (phase === 'calling') status = 'Llamando… esperando que conteste';
    else if (phase === 'incoming') status = 'Te está llamando';
    else if (phase === 'active') {
      status = micNote || (callReconnecting ? 'Reconectando…' :
          (callConnected ? 'En llamada' : 'Conectando audio…'));
    }
    let actions = '';
    if (phase === 'calling') {
      actions = actionButton('cancel', 'red', 'end', 'Cancelar llamada');
    } else if (phase === 'incoming') {
      actions = actionButton('decline', 'red', 'end', 'Rechazar') +
          actionButton('accept', 'green', 'call', 'Contestar');
    } else {
      actions = actionButton('mute', 'soft', micMuted ? 'micOff' : 'mic',
              micMuted ? 'Activar mic.' : 'Silenciar', micMuted ? ' ecs-on' : '') +
          (speakerDeviceId ? actionButton('speaker', 'soft', 'speaker',
              'Altavoz', speakerOn ? ' ecs-on' : '') : '') +
          actionButton('hangup', 'red', 'end', 'Colgar');
    }
    callScreen.className = 'express-call-screen';
    callScreen.setAttribute('data-phase', phase);
    callScreen.innerHTML =
        '<div class="ecs-top">Express · Llamada de voz</div>' +
        '<div class="ecs-mid"><div class="ecs-avatar"></div>' +
        '<div class="ecs-name"></div><div class="ecs-status"></div>' +
        '<div class="ecs-time"></div></div>' +
        '<div class="ecs-actions">' + actions + '</div>';
    const put = (selector, text) => {
      const el = callScreen.querySelector(selector);
      if (el) el.textContent = text;
    };
    put('.ecs-avatar', name.slice(0, 1).toLocaleUpperCase() || 'E');
    put('.ecs-name', name);
    put('.ecs-status', status);
    put('.ecs-time', phase === 'active' ? currentClockText() : '');
  }

  function currentClockText() {
    const elapsed = callStartedAt
        ? Math.max(0, Math.floor((Date.now() - callStartedAt) / 1000)) : 0;
    return String(Math.floor(elapsed / 60)).padStart(2, '0') + ':' +
        String(elapsed % 60).padStart(2, '0');
  }

  // The SDK reconnects by itself and may not announce the recovery, so the
  // notice also clears on its own after a while.
  function setReconnecting(on) {
    if (reconnectTimer !== null) { clearTimeout(reconnectTimer); reconnectTimer = null; }
    const changed = callReconnecting !== on;
    callReconnecting = on;
    if (on && typeof setTimeout === 'function') {
      reconnectTimer = setTimeout(() => setReconnecting(false), 20000);
    }
    if (changed && callScreen && callPhase === 'active') paintCallScreen();
  }

  // Ring sounds. The Zego kit only plays a ringtone on desktop and only with
  // a configured file, so on phones nothing rang. Our own screen makes the
  // tone with WebAudio: ring for the one receiving, ring-back for the caller.
  let audioCtx = null;
  let toneTimer = null;
  let toneKind = '';

  function ensureAudio() {
    try {
      if (!audioCtx) {
        const Ctx = window.AudioContext || window.webkitAudioContext;
        if (typeof Ctx !== 'function') return null;
        audioCtx = new Ctx();
      }
      if (audioCtx.state === 'suspended' && typeof audioCtx.resume === 'function') {
        const resumed = audioCtx.resume();
        if (resumed && typeof resumed.catch === 'function') resumed.catch(() => {});
      }
      return audioCtx;
    } catch (_) {
      return null;
    }
  }

  // Browsers only allow sound after a tap: prepare audio on the first one so
  // a call that arrives later can ring.
  function installAudioUnlock() {
    if (typeof document.addEventListener !== 'function') return;
    const unlock = () => { ensureAudio(); };
    ['pointerdown', 'touchstart', 'keydown', 'click'].forEach((type) => {
      try { document.addEventListener(type, unlock, {passive: true}); } catch (_) {}
    });
  }

  function beep(ctx, freq, start, length) {
    const osc = ctx.createOscillator();
    const gain = ctx.createGain();
    osc.type = 'sine';
    osc.frequency.value = freq;
    gain.gain.setValueAtTime(0.0001, start);
    gain.gain.exponentialRampToValueAtTime(0.28, start + 0.03);
    gain.gain.setValueAtTime(0.28, start + length - 0.05);
    gain.gain.exponentialRampToValueAtTime(0.0001, start + length);
    osc.connect(gain);
    gain.connect(ctx.destination);
    osc.start(start);
    osc.stop(start + length + 0.02);
  }

  function playRingCycle() {
    const ctx = ensureAudio();
    if (!ctx || !toneKind) return;
    try {
      const now = ctx.currentTime + 0.02;
      if (toneKind === 'incoming') {
        beep(ctx, 880, now, 0.4);
        beep(ctx, 660, now + 0.5, 0.4);
        beep(ctx, 880, now + 1.0, 0.4);
        if (typeof navigator !== 'undefined' && navigator.vibrate) {
          navigator.vibrate([400, 150, 400, 150, 400]);
        }
      } else {
        beep(ctx, 425, now, 1.0);
      }
    } catch (_) {}
  }

  function stopRing() {
    if (toneTimer !== null) { try { clearInterval(toneTimer); } catch (_) {} toneTimer = null; }
    toneKind = '';
    try {
      if (typeof navigator !== 'undefined' && navigator.vibrate) navigator.vibrate(0);
    } catch (_) {}
  }

  function updateRing(phase) {
    const kind = phase === 'incoming' ? 'incoming' : (phase === 'calling' ? 'calling' : '');
    if (kind === toneKind) return;
    stopRing();
    if (!kind || typeof setInterval !== 'function') return;
    if (!ensureAudio()) return;
    toneKind = kind;
    playRingCycle();
    toneTimer = setInterval(playRingCycle, kind === 'incoming' ? 3000 : 4000);
  }

  function stopEndPoll() {
    if (endPollTimer !== null) {
      try { clearInterval(endPollTimer); } catch (_) {}
      endPollTimer = null;
    }
    endPollBusy = false;
  }

  async function checkCallEnded() {
    const id = lastCallID;
    if (endPollBusy || !id || typeof window.expressWebVoiceCallEnded !== 'function') return;
    if (Date.now() - endPollStartedAt > 6 * 60 * 1000) { stopEndPoll(); return; }
    endPollBusy = true;
    try {
      const ended = await window.expressWebVoiceCallEnded(id);
      if (ended === true && endPollTimer !== null && lastCallID === id) {
        stopEndPoll();
        if (callEngine) callEngine.hangup(true);
        else endCall(true);
      }
    } catch (_) {
    } finally {
      endPollBusy = false;
    }
  }

  function startEndPoll() {
    if (endPollTimer !== null || typeof setInterval !== 'function') return;
    endPollStartedAt = Date.now();
    endPollTimer = setInterval(checkCallEnded, 3000);
  }

  function paintCallClock(text) {
    if (!callScreen || callPhase !== 'active') return;
    const el = callScreen.querySelector('.ecs-time');
    if (el) el.textContent = text;
  }

  // Returns true when our own screen is showing. false = kit's UI stays.
  function showCallScreen(phase) {
    if (ownScreenSuppressed || window.expressCallScreenEnabled === false) {
      return false;
    }
    try {
      ensureCallScreenStyle();
      if (!callScreen) {
        const root = document.createElement('div');
        root.id = CALL_SCREEN_ID;
        root.setAttribute('role', 'dialog');
        root.setAttribute('aria-label', 'Llamada de voz');
        if (root.addEventListener) root.addEventListener('click', onCallScreenClick);
        document.body.appendChild(root);
        callScreen = root;
        detectSpeaker();
      }
      callPhase = phase;
      paintCallScreen();
      if (phase === 'active') startEndPoll();
      updateRing(phase);
      if (callScreenTimer !== null) { clearTimeout(callScreenTimer); callScreenTimer = null; }
      // Safety net: a ringing screen never stays forever.
      if (phase !== 'active' && typeof setTimeout === 'function') {
        callScreenTimer = setTimeout(hideCallScreen, 70000);
      }
      return true;
    } catch (_) {
      hideCallScreen();
      ownScreenSuppressed = true;
      return false;
    }
  }

  function hideCallScreen() {
    if (callScreenTimer !== null) { clearTimeout(callScreenTimer); callScreenTimer = null; }
    if (callScreen) { try { callScreen.remove(); } catch (_) {} }
    callScreen = null;
    callPhase = '';
    setReconnecting(false);
    stopRing();
  }

  // Leaves the kit's own screen visible for the rest of this call.
  function fallBackToKitScreen() {
    ownScreenSuppressed = true;
    hideCallScreen();
  }

  // Presses one of the kit's own buttons by its (English or Spanish) label.
  function clickKitButton(labels) {
    if (!document.querySelectorAll) return false;
    let target = null;
    const all = document.querySelectorAll('button, [role="button"], div, span, a');
    for (const el of all) {
      if (callScreen && callScreen.contains && callScreen.contains(el)) continue;
      if (el.closest && el.closest('flutter-view, flt-glass-pane, flt-semantics-host')) continue;
      const text = String(el.textContent || '').trim().toLowerCase();
      if (text && labels.includes(text)) target = el; // deepest match wins
    }
    if (!target) return false;
    target.click();
    return true;
  }

  function onCallScreenClick(event) {
    let el = event && event.target;
    while (el && el !== callScreen &&
        !(el.getAttribute && el.getAttribute('data-act'))) {
      el = el.parentNode;
    }
    const act = el && el.getAttribute ? el.getAttribute('data-act') : '';
    if (callEngine) {
      onEngineAct(callEngine, act);
      return;
    }
    if (act === 'accept') {
      if (clickKitButton(['accept', 'aceptar'])) {
        emitCallEvent('accepted');
        callConnected = false;
        showCallScreen('active');
      } else {
        fallBackToKitScreen();
      }
    } else if (act === 'decline') {
      if (clickKitButton(['decline', 'rechazar'])) {
        hideRingBanner(); emitCallEvent('declined');
      } else fallBackToKitScreen();
    } else if (act === 'cancel') {
      cancelOutgoingCall();
    } else if (act === 'hangup') {
      endCall();
    } else if (act === 'mute') {
      const next = !micMuted;
      if (applyMicMute(next)) { micMuted = next; micNote = ''; }
      else micNote = 'No se pudo cambiar el micrófono';
      paintCallScreen();
    } else if (act === 'speaker') {
      const next = !speakerOn;
      applySpeaker(next).then((ok) => {
        if (ok) speakerOn = next;
        paintCallScreen();
      });
    }
  }

  function onEngineAct(engine, act) {
    if (act === 'accept' || act === 'decline' || act === 'cancel' ||
        act === 'hangup') {
      engine[act]();
    } else if (act === 'mute' || act === 'speaker') {
      const next = act === 'mute' ? !micMuted : !speakerOn;
      Promise.resolve(engine[act](next)).then((ok) => {
        if (callEngine !== engine) return;
        if (act === 'speaker') {
          if (ok) speakerOn = next;
        } else if (ok) {
          micMuted = next; micNote = '';
        } else {
          micNote = 'No se pudo cambiar el micrófono';
        }
        paintCallScreen();
      });
    }
  }

  // Cancels a call that is still ringing, with one tap: the other phone stops
  // ringing and no screen is left behind. If the invitation is still being
  // sent, it is cancelled as soon as the kit confirms it.
  function cancelOutgoingCall() {
    emitCallEvent('cancelled');
    lastCallID = '';
    const cancel = cancelOutgoing;
    cancelOutgoing = null;
    cancelRequested = !cancel;
    hideRingBanner();
    if (cancel) { try { cancel(); } catch (_) {} }
  }

  // Own hang-up that does not depend on the kit's buttons, which stop
  // responding after a media-server disconnect. Tears the kit down and
  // signs back in so this browser can still receive calls.
  async function endCall(peerAlreadyEnded) {
    // Log how this call ended (once) so the server frees the line for a
    // new call: "ended" if it was connected, "cancelled" if it was ringing.
    if (activeCallID) {
      emitCallEvent(callPhase === 'active' || callConnected ? 'ended' : 'cancelled');
    }
    const recovery = {id: currentID, name: currentName,
        appID: currentAppID, token: currentToken};
    // Really leave the room first, so Zego tells the other side right away;
    // only then tear the kit down (the plain destroy stays as the fallback
    // because the kit's own buttons can be dead after a media disconnect).
    const leaving = kit;
    stopEndPoll();
    lastCallID = '';
    hideRingBanner();
    resetOwnScreen();
    if (!peerAlreadyEnded && leaving && typeof leaving.hangUp === 'function') {
      try { leaving.hangUp(); } catch (_) {}
      if (typeof setTimeout === 'function') {
        await new Promise((resolve) => setTimeout(resolve, 400));
      }
    }
    hideCallScreen();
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
  // Dart registers window.expressWebVoiceEvent(name, detail) to log call
  // events (accepted, declined, missed, cancelled, ended, network).
  let activeCallID = '';
  function emitCallEvent(name, detail) {
    const callID = activeCallID;
    if (name !== 'network' && name !== 'accepted') activeCallID = '';
    try {
      if (typeof window.expressWebVoiceEvent === 'function') {
        window.expressWebVoiceEvent(String(name), String(detail || ''), callID);
      }
    } catch (_) {}
  }

  if (typeof window.alert === 'function') {
    window.alert = function (message) {
      try { console.warn('[express-voice]', message); } catch (_) {}
      const text = String(message || '');
      if (/error|disconnect|timeout|connect|state/i.test(text)) {
        emitCallEvent('network', text.slice(0, 200));
        if (callPhase === 'active') setReconnecting(true);
      }
    };
  }

  // The kit only ships English (and Chinese) texts: translate them.
  const TEXTS = {
    'Calling…': 'Llamando…', 'Calling...': 'Llamando…',
    'Incoming call...': 'Llamada entrante…',
    'Decline': 'Rechazar', 'Accept': 'Aceptar', 'End call': 'Colgar',
    'Microphone ON': 'Micrófono activado', 'Microphone OFF': 'Micrófono apagado',
    'Speaker ON': 'Altavoz activado', 'Speaker OFF': 'Altavoz apagado',
    'Cancel call': 'Cancelar llamada', 'Settings': 'Ajustes', 'Cancelled invitation': 'Llamada cancelada',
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
  installAudioUnlock();

  function updatePhoneStatus(connected) {
    callConnected = connected;
    if (connected) setReconnecting(false);
    if (connected && micMuted) applyMicMute(true);
    if (callScreen && callPhase === 'active') paintCallScreen();
    if (!phoneView) return;
    const status = phoneView.querySelector('.express-phone-status');
    if (status) status.textContent = connected
        ? 'En llamada' : 'Conectando audio…';
  }

  function displayPhoneView() {
    hideRingBanner();
    removePhoneView(true);
    startEndPoll();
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
    `;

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
      paintCallClock(minutes + ':' + seconds);
    }, 1000);
    showCallScreen('active');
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
      invitationConfig = {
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
          // The other side hung up: close this side too, otherwise it keeps
          // showing "En llamada" until the user presses Colgar.
          onUserLeave: (users) => {
            const others = (Array.isArray(users) ? users : []).filter(
                (u) => u && u.userID && u.userID !== currentID);
            if (others.length === 0 && Array.isArray(users) && users.length) return;
            endCall();
          },
          onLeaveRoom: () => removePhoneView(),
        }),
        onIncomingCallReceived: (callID, caller, callType, callees, data) => {
          resetOwnScreen();
          activeCallID = String(callID || '');
          lastCallID = activeCallID;
          peerName = resolveCallerName(caller, data);
          if (!showCallScreen('incoming')) {
            showRingBanner(peerName + ' te está llamando');
          }
          // The kit leaves the caller's name empty on this side: ask Express.
          if (peerName === GENERIC_PEER && caller && caller.userID &&
              typeof window.expressWebVoiceResolveName === 'function') {
            const asked = caller.userID;
            Promise.resolve(window.expressWebVoiceResolveName(asked)).then((name) => {
              const clean = usableName(name);
              if (!clean || peerName !== GENERIC_PEER) return;
              peerName = clean;
              if (callScreen && callPhase === 'incoming') paintCallScreen();
            }).catch(() => {});
          }
        },
        onIncomingCallCanceled: () => { hideRingBanner(); emitCallEvent('cancelled'); },
        onIncomingCallTimeout: () => hideRingBanner(),
        onWaitingPageWhenSending: (callType, callees, cancel) => {
          cancelOutgoing = cancel;
          if (cancelRequested) cancelOutgoingCall();
        },
        onOutgoingCallAccepted: () => { hideRingBanner(); emitCallEvent('accepted'); },
        onOutgoingCallDeclined: () => { hideRingBanner(); emitCallEvent('declined'); },
        onOutgoingCallRejectedCauseBusy: () => { hideRingBanner(); emitCallEvent('declined', 'busy'); },
        onOutgoingCallTimeout: () => { hideRingBanner(); emitCallEvent('missed'); },
        onCallInvitationEnded: () => {
          stopEndPoll(); lastCallID = '';
          cancelOutgoing = null;
          resetOwnScreen(); hideRingBanner(); removePhoneView(); emitCallEvent('ended');
        },
      };
      instance.setCallInvitationConfig(invitationConfig);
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

  async function send(callID, peerUserID, peerUserName, timeout, resourceID,
      callerLabel) {
    if (pendingInit) await pendingInit;
    if (!kit) throw new Error('voice_web_not_ready');
    if (!callID || !peerUserID || peerUserID === currentID) {
      throw new Error('voice_invalid_peer');
    }
    peerName = peerUserName || GENERIC_PEER;
    resetOwnScreen();
    activeCallID = String(callID || '');
    lastCallID = activeCallID;
    cancelOutgoing = null;
    cancelRequested = false;
    const api = window.ZegoUIKitPrebuilt;
    const options = {
      callees: [{userID: peerUserID, userName: peerUserName || 'Express'}],
      callType: api.InvitationTypeVoiceCall,
      timeout: Math.min(60, Math.max(1, Number(timeout) || 30)),
      // Explicit room ID supplied by our authorized Zego Edge Function.
      roomID: callID,
      data: JSON.stringify({app: 'express', type: 'private_trip_voice',
          callerName: usableName(callerLabel) || usableName(currentName)}),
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
      const ownScreen = showCallScreen('calling');
      if (!ownScreen) {
        showRingBanner('Llamando… esperando que conteste ' + peerName);
      }
      // Only one calling screen: the kit's waiting page is the fallback.
      kit.setCallInvitationConfig({...invitationConfig,
        enableCustomCallInvitationWaitingPage: ownScreen});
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
      if (cancelRequested) return true;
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
    // The new ZIM login can take several seconds on a slow network: keep
    // retrying with growing waits before giving up.
    for (const delay of [1000, 1500, 2500, 3500]) {
      await sleep(delay);
      if (cancelRequested) return true;
      try {
        await sendOnce();
        return true;
      } catch (error) {
        if (!wasSignedOut(error)) throw error;
      }
    }
    hideRingBanner();
    throw new Error('voice_zim_not_connected');
  }

  // La parte visible (pantalla, timbre, reloj y eventos) para otro proveedor.
  let noticeTimer = null;
  window.expressCallUi = {
    registerEngine(engine) { callEngine = engine || null; },
    open(phase, name, callID) {
      if (noticeTimer !== null) { clearTimeout(noticeTimer); noticeTimer = null; }
      hideRingBanner();
      removePhoneView();
      peerName = usableName(name) || GENERIC_PEER;
      activeCallID = String(callID || '');
      lastCallID = activeCallID;
      return showCallScreen(phase);
    },
    phase(phase) { return showCallScreen(phase); },
    setName(name) {
      const clean = usableName(name);
      if (!clean || peerName !== GENERIC_PEER) return;
      peerName = clean;
      if (callScreen) paintCallScreen();
    },
    // Audio en marcha: arranca el reloj una sola vez.
    connected() {
      if (!phoneView) displayPhoneView();
      updatePhoneStatus(true);
    },
    reconnecting(on) { setReconnecting(!!on); },
    hide() {
      lastCallID = '';
      removePhoneView();
      hideRingBanner();
    },
    emit: emitCallEvent,
    applySpeaker,
    notice(text) {
      showRingBanner(text);
      if (typeof setTimeout === 'function') {
        noticeTimer = setTimeout(hideRingBanner, 6000);
      }
    },
  };

  window.expressWebVoiceInit = initialize;
  window.expressWebVoiceSend = send;
  // La app no cambia de proveedor mientras hay una llamada en pantalla.
  window.expressWebCallActive = () => !!(callScreen || phoneView || ringBanner);
  window.expressWebVoiceRelease = () => {
    forgetKit();
    return true;
  };
})();
