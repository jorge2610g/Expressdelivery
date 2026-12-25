/**
 * Llamadas de voz privadas con Stream (getstream.io Video) en el navegador.
 * Usa la misma pantalla que ZEGO (window.expressCallUi, de
 * express_voice_call.js). La librería de Stream no está en el repositorio: se
 * descarga solo cuando el servidor responde provider 'stream'.
 *
 * El token lo firma la función 'zego-call'; aquí nunca llega el secreto.
 */
(function () {
  'use strict';
  // Versión fija. No se usa el +esm de jsDelivr: apunta a una dependencia
  // (sdp-transform) que responde 404 y la librería no llega a cargar.
  const SDK_URL = 'https://esm.sh/@stream-io/video-client@1.69.0';
  const NO_ANSWER_MS = 30000;
  // Red de seguridad: una entrante nunca queda sonando para siempre.
  const INCOMING_MS = 35000;

  let sdk = null;
  let client = null;
  let clientKey = '';
  let myID = '';
  let latestToken = '';
  // Conectar y soltar van en fila: nunca se cruzan.
  let queue = Promise.resolve();
  let unsubscribe = [];
  // La llamada en curso, entrante o saliente. Solo una a la vez.
  let current = null;

  const ui = () => window.expressCallUi;

  function enqueue(action) {
    const result = queue.then(action);
    queue = result.catch(() => {});
    return result;
  }

  function loadSdk() {
    if (!sdk) {
      const load = window.expressStreamSdkLoader || (() => import(SDK_URL));
      sdk = Promise.resolve().then(load).catch((error) => {
        sdk = null; // Permite reintentar tras un fallo de red.
        throw error;
      });
    }
    return sdk;
  }

  function sdkCall(type, id) {
    return client.call(type, id, {reuseInstance: true});
  }

  async function attempt(action) {
    try { await action(); return true; } catch (_) { return false; }
  }

  // Cuelga o rechaza avisando el motivo. leave({reject}) solo rechaza mientras
  // la llamada está sonando; si ya se entró hay que rechazar aparte.
  async function rejectAndLeave(call, reason) {
    if (!call) return;
    if (call.state && call.state.callingState === 'ringing') {
      if (await attempt(() => call.leave({reject: true, reason}))) return;
    }
    await attempt(() => call.reject(reason));
    await attempt(() => call.leave());
  }

  function newSession(type, id, incoming) {
    const session = {type, id, cid: type + ':' + id, incoming, call: null,
      accepted: false, accepting: false, closed: false, timer: null,
      subs: [], audio: new Map(), speakerOn: false};
    session.engine = {
      accept: () => accept(session),
      decline: () => decline(session),
      cancel: () => cancel(session),
      hangup: (peerEnded) => hangup(session, peerEnded),
      mute: (muted) => mute(session, muted),
      speaker: (on) => speaker(session, on),
    };
    return session;
  }

  // Cierra la pantalla y libera todo para poder recibir otra llamada. El evento
  // se emite antes de ocultar y solo una vez por llamada.
  function finish(session, event, detail) {
    if (session.closed) return false;
    session.closed = true;
    if (session.timer !== null) { clearTimeout(session.timer); session.timer = null; }
    for (const stop of session.subs.splice(0)) {
      try { stop(); } catch (_) {}
    }
    for (const item of session.audio.values()) removeAudio(item);
    session.audio.clear();
    if (current === session) {
      current = null;
      ui().registerEngine(null);
      if (event) ui().emit(event, detail);
      ui().hide();
    }
    return true;
  }

  function removeAudio(item) {
    try { if (item.unbind) item.unbind(); } catch (_) {}
    try { item.element.srcObject = null; item.element.remove(); } catch (_) {}
  }

  function syncAudio(session, participants) {
    if (session.closed) return;
    const present = new Set();
    for (const participant of participants || []) {
      const id = participant.sessionId;
      present.add(id);
      if (session.audio.has(id)) continue;
      const element = document.createElement('audio');
      element.autoplay = true;
      element.playsInline = true;
      if (element.setAttribute) element.setAttribute('playsinline', '');
      document.body.appendChild(element);
      const unbind = session.call.bindAudioElement(element, id);
      session.audio.set(id, {element, unbind});
      if (session.speakerOn) ui().applySpeaker(true);
    }
    for (const [id, item] of session.audio) {
      if (present.has(id)) continue;
      removeAudio(item);
      session.audio.delete(id);
    }
    if (present.size > 0) {
      // Si se perdió el aviso de «contestó», la otra persona ya está dentro.
      markAccepted(session);
      ui().connected();
    }
  }

  function markAccepted(session) {
    if (session.closed || session.accepted) return;
    session.accepted = true;
    if (session.timer !== null) { clearTimeout(session.timer); session.timer = null; }
    ui().phase('active');
    ui().emit('accepted');
  }

  function watch(session) {
    const state = session.call.state;
    const listen = (stream, next) => {
      if (session.closed || !stream || !stream.subscribe) return;
      const subscription = stream.subscribe(next);
      if (session.closed) subscription.unsubscribe();
      else session.subs.push(() => subscription.unsubscribe());
    };
    listen(state.remoteParticipants$, (list) => syncAudio(session, list));
    let lost = false;
    listen(state.callingState$, (value) => {
      if (session.closed) return;
      if (value === 'reconnecting' || value === 'migrating' || value === 'offline') {
        if (!lost) ui().emit('network', 'stream_' + value);
        lost = true;
        ui().reconnecting(true);
      } else if (value === 'joined') {
        lost = false;
        ui().reconnecting(false);
      } else if (value === 'reconnecting-failed') {
        hangup(session);
      } else if (value === 'left') {
        finish(session, session.accepted ? 'ended' : 'cancelled');
      }
    });
  }

  async function enableMicrophone(call) {
    // Solo voz: la cámara se apaga antes de entrar.
    await attempt(() => call.camera.disable());
    try {
      await call.microphone.enable();
    } catch (_) {
      throw new Error('voice_microphone_denied');
    }
  }

  async function accept(session) {
    if (session.closed || session.accepting || !session.incoming) return;
    session.accepting = true;
    if (session.timer !== null) { clearTimeout(session.timer); session.timer = null; }
    ui().phase('active');
    try {
      const call = session.call = sdkCall(session.type, session.id);
      await enableMicrophone(call);
      if (session.closed) return;
      // join() ya acepta una llamada que está sonando.
      const ringing = call.ringing === true;
      await call.join();
      if (!ringing) await attempt(() => call.accept());
      if (session.closed) { await attempt(() => call.leave()); return; }
      markAccepted(session);
      watch(session);
    } catch (error) {
      if (session.closed) return;
      const denied = String(error && error.message) === 'voice_microphone_denied';
      const call = session.call;
      finish(session, 'declined');
      ui().notice(denied
          ? 'Permite el micrófono para contestar la llamada.'
          : 'No se pudo conectar la llamada.');
      await rejectAndLeave(call, 'decline');
    }
  }

  async function decline(session) {
    if (session.closed) return;
    const call = session.call || sdkCall(session.type, session.id);
    finish(session, 'declined');
    await rejectAndLeave(call, 'decline');
  }

  async function cancel(session) {
    if (session.closed) return;
    const call = session.call;
    finish(session, 'cancelled');
    await rejectAndLeave(call, 'cancel');
  }

  async function hangup(session, peerEnded) {
    if (session.closed) return;
    const call = session.call;
    finish(session, session.accepted ? 'ended' : 'cancelled');
    if (!call) return;
    if (!session.accepted && !session.incoming) {
      await rejectAndLeave(call, 'cancel');
      return;
    }
    // endCall() cierra la llamada para los dos; si la cuenta no puede, se sale.
    if (!peerEnded) await attempt(() => call.endCall());
    await attempt(() => call.leave());
  }

  async function mute(session, muted) {
    if (!session.call) return false;
    return attempt(() => muted
        ? session.call.microphone.disable()
        : session.call.microphone.enable());
  }

  async function speaker(session, on) {
    const ok = await ui().applySpeaker(on);
    if (ok) session.speakerOn = on;
    return ok;
  }

  function onRing(event) {
    const info = event && event.call;
    if (!info) return;
    const creator = (info.created_by && info.created_by.id) || '';
    if (creator === myID) return;
    const session = newSession(info.type, info.id, true);
    if (current) {
      if (current.cid === session.cid) return;
      attempt(() => sdkCall(info.type, info.id).reject('busy'));
      return;
    }
    const name = (info.custom && info.custom.callerName) || '';
    current = session;
    ui().registerEngine(session.engine);
    if (!ui().open('incoming', name, info.id)) {
      finish(session);
      return;
    }
    session.timer = setTimeout(() => finish(session, 'missed'), INCOMING_MS);
    if (!name && creator &&
        typeof window.expressWebVoiceResolveName === 'function') {
      Promise.resolve(window.expressWebVoiceResolveName(creator)).then((found) => {
        if (current === session) ui().setName(found);
      }).catch(() => {});
    }
  }

  // La llamada en curso, solo si el aviso es de ella.
  function mine(event) {
    return current && event && event.call_cid === current.cid ? current : null;
  }

  function onAccepted(event) {
    const session = mine(event);
    if (!session) return;
    const who = event.user && event.user.id;
    if (!session.incoming) {
      if (who !== myID) markAccepted(session);
    } else if (who === myID && !session.accepting) {
      finish(session); // Contestada en otro dispositivo.
    }
  }

  function onRejected(event) {
    const session = mine(event);
    if (!session) return;
    const who = event.user && event.user.id;
    const call = session.call;
    let closed = false;
    if (!session.incoming) {
      if (who === myID || session.accepted) return;
      closed = event.reason === 'timeout'
          ? finish(session, 'missed')
          : finish(session, 'declined', event.reason === 'busy' ? 'busy' : '');
    } else if (who === myID) {
      if (session.accepting) return;
      closed = finish(session, event.reason === 'timeout' ? 'missed' : undefined);
    } else {
      closed = finish(session, session.accepted ? 'ended'
          : (event.reason === 'timeout' ? 'missed' : 'cancelled'));
    }
    if (closed && call) attempt(() => call.leave());
  }

  function closeFromServer(session, event) {
    const call = session.call;
    if (finish(session, event) && call) attempt(() => call.leave());
  }

  function onMissed(event) {
    const session = mine(event);
    if (session && !session.accepted) closeFromServer(session, 'missed');
  }

  function onEnded(event) {
    const session = mine(event);
    if (session) {
      closeFromServer(session, session.accepted ? 'ended' : 'cancelled');
    }
  }

  function onParticipantLeft(event) {
    const session = mine(event);
    const who = event && event.participant && event.participant.user &&
        event.participant.user.id;
    if (session && session.accepted && who && who !== myID) {
      closeFromServer(session, 'ended');
    }
  }

  async function disconnect() {
    for (const stop of unsubscribe.splice(0)) {
      try { stop(); } catch (_) {}
    }
    const old = client;
    client = null;
    clientKey = '';
    myID = '';
    if (old) await attempt(() => old.disconnectUser());
  }

  // Idempotente para la misma persona: solo renueva el token.
  async function init(apiKey, token, userID, userName) {
    if (!apiKey || !token || !userID) throw new Error('voice_session_invalid');
    return enqueue(() => connect(apiKey, token, userID, userName));
  }

  async function connect(apiKey, token, userID, userName) {
    const key = apiKey + '|' + userID;
    latestToken = token;
    if (client && clientKey === key) return true;
    const module = await loadSdk();
    if (current) await hangup(current);
    await disconnect();
    const next = new module.StreamVideoClient({apiKey});
    myID = userID;
    client = next;
    const on = (name, handler) => unsubscribe.push(next.on(name, handler));
    on('call.ring', onRing);
    on('call.accepted', onAccepted);
    on('call.rejected', onRejected);
    on('call.missed', onMissed);
    on('call.ended', onEnded);
    on('call.session_participant_left', onParticipantLeft);
    try {
      await next.connectUser({id: userID, name: userName || 'Express'},
          () => Promise.resolve(latestToken));
    } catch (error) {
      await disconnect();
      throw error;
    }
    clientKey = key;
    return true;
  }

  // Quien llama. El servidor ya creó la llamada y la hizo sonar.
  async function start(callType, callID, peerUserName) {
    await queue;
    if (!client) throw new Error('voice_web_not_ready');
    if (current) throw new Error('voice_busy');
    const session = newSession(callType || 'default', callID, false);
    current = session;
    ui().registerEngine(session.engine);
    if (!ui().open('calling', peerUserName, callID)) {
      finish(session);
      throw new Error('voice_screen_unavailable');
    }
    try {
      const call = session.call = sdkCall(session.type, callID);
      session.timer = setTimeout(() => {
        if (session.accepted) return;
        finish(session, 'missed');
        rejectAndLeave(call, 'timeout');
      }, NO_ANSWER_MS);
      await call.get();
      if (session.closed) return true;
      await enableMicrophone(call);
      if (session.closed) return true;
      await call.join();
      // Cancelada o rechazada mientras entraba: se sale otra vez.
      if (session.closed) { await attempt(() => call.leave()); return true; }
      watch(session);
      return true;
    } catch (error) {
      if (session.closed) return true;
      const call = session.call;
      // Sin evento: la app registra la llamada como fallida.
      finish(session);
      await rejectAndLeave(call, 'cancel');
      throw error;
    }
  }

  window.expressStreamVoiceInit = init;
  window.expressStreamVoiceStart = start;
  window.expressStreamVoiceRelease = () => {
    const ending = current ? hangup(current) : Promise.resolve();
    enqueue(() => ending.then(disconnect));
    return true;
  };
})();
