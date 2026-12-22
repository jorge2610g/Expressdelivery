// Minimal DOM + ZEGO Web SDK contract harness. No real credentials or network.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');

test('Taxi and Envíos open only a phone-style audio room', async () => {
  const nodes = [];
  const makeNode = (tag) => {
    const slots = new Map();
    const node = {
      tagName: tag, id: '', className: '', innerHTML: '',
      textContent: '', attributes: {}, removed: false,
      setAttribute(key, val) { this.attributes[key] = val; },
      querySelector(selector) {
        if (!slots.has(selector)) slots.set(selector, {textContent: ''});
        return slots.get(selector);
      },
      remove() { this.removed = true; }
    };
    return node;
  };
  const document = {
    head: {appendChild(el) { nodes.push(el); }},
    body: {appendChild(el) { nodes.push(el); }},
    createElement: makeNode,
    getElementById(id) { return nodes.find((el) => el.id === id && !el.removed); }
  };
  let options;
  let config;
  let destroyed = false;
  const ZegoUIKitPrebuilt = {
    InvitationTypeVoiceCall: 1,
    generateKitTokenForProduction: () => 'signed_kit_token',
    create: () => ({
      addPlugins: ({ZIM}) => assert.ok(ZIM),
      setCallInvitationConfig(value) {config = value;},
      async sendCallInvitation(value) {options = value; return {errorInvitees: []};},
      destroy() {destroyed = true;}
    })
  };
  const window = {ZIM: {}, ZegoUIKitPrebuilt};
  let timerOn = false;
  const script = fs.readFileSync('web/express_voice_call.js','utf8');
  vm.runInNewContext(script, {
    window, document, Date,
    setInterval: () => {timerOn = true; return 13;},
    clearInterval: () => {timerOn = false;},
  }, {filename: 'web/express_voice_call.js'});
  assert.equal(await window.expressWebVoiceInit(123456, 'signed_token_04', 'me', 'Mi nombre'), true);
  assert.equal(config.enableNotifyWhenAppRunningInBackgroundOrQuit, true);
  const room = config.onSetRoomConfigBeforeJoining(ZegoUIKitPrebuilt.InvitationTypeVoiceCall);
  assert.equal(room.turnOnCameraWhenJoining, false);
  assert.equal(room.turnOnMicrophoneWhenJoining, true);
  assert.equal(room.showMyCameraToggleButton, false);
  assert.equal(room.showMyMicrophoneToggleButton, true);
  assert.equal(room.showAudioVideoSettingsButton, false);
  assert.equal(room.showScreenSharingButton, false);
  assert.equal(room.showOnlyAudioUser, false);
  assert.equal(room.showNonVideoUser, false);
  assert.equal(room.autoHideFooter, false);
  assert.equal(room.showTextChat, false);

  // Callee gets the real caller name from the invitation, never a phone number.
  config.onIncomingCallReceived('call-in', {userName:'Cliente de Express'});
  room.onJoinRoom();
  let panel = nodes.find((el) => el.className === 'express-phone-view');
  assert.ok(panel);
  assert.equal(panel.attributes['aria-hidden'], 'true');
  assert.equal(panel.querySelector('.express-phone-peer').textContent, 'Cliente de Express');
  assert.match(panel.innerHTML, /Conectando audio…/);
  assert.equal(timerOn, true);
  room.onUserJoin();
  assert.equal(panel.querySelector('.express-phone-status').textContent, 'En llamada');
  room.onLeaveRoom();
  assert.equal(panel.removed, true);
  assert.equal(timerOn, false);

  // When the other side hangs up, this side closes too (and ignores its own leave).
  const events = [];
  window.expressWebVoiceEvent = (name) => events.push(name);
  room.onJoinRoom();
  room.onUserLeave([{userID: 'me'}]);
  assert.deepEqual(events, []);
  room.onUserLeave([{userID: 'peer'}]);
  assert.deepEqual(events, ['ended']);
  window.expressWebVoiceEvent = undefined;

  // Caller uses the same room configuration and keeps invitation signaling.
  assert.equal(await window.expressWebVoiceSend('call-out','peer','Conductor',30), true);
  assert.equal(options.callType, ZegoUIKitPrebuilt.InvitationTypeVoiceCall);
  assert.equal(options.roomID, 'call-out');
  room.onJoinRoom();
  panel = nodes.filter((el) => el.className === 'express-phone-view').at(-1);
  assert.equal(panel.querySelector('.express-phone-peer').textContent, 'Conductor');
  config.onCallInvitationEnded();
  assert.equal(panel.removed, true);
  assert.equal(window.expressWebVoiceRelease(), true);
  assert.equal(destroyed, true);
});

test('Express call screen: phases, own caller name, mute and Zego fallback', async () => {
  const nodes = [];
  const makeNode = (tag) => {
    const slots = new Map();
    const node = {
      tagName: tag, id: '', className: '', innerHTML: '', textContent: '',
      attributes: {}, removed: false, listeners: {},
      setAttribute(key, val) { this.attributes[key] = val; },
      getAttribute(key) { return this.attributes[key]; },
      addEventListener(type, fn) { this.listeners[type] = fn; },
      querySelector(selector) {
        if (!slots.has(selector)) slots.set(selector, {textContent: ''});
        return slots.get(selector);
      },
      remove() { this.removed = true; },
      click() { this.clicked = true; },
      contains() { return false; },
    };
    return node;
  };
  // Kit buttons that exist in the page: the screen presses them by label.
  const kitButtons = [];
  const document = {
    head: {appendChild(el) { nodes.push(el); }},
    body: {appendChild(el) { nodes.push(el); }},
    createElement: makeNode,
    getElementById(id) { return nodes.find((el) => el.id === id && !el.removed); },
    querySelectorAll() { return kitButtons; },
  };
  let config;
  const sender = {track: {kind: 'audio', enabled: true}};
  class FakePC {
    constructor() { this.connectionState = 'connected'; }
    getSenders() { return [sender]; }
  }
  const window = {
    ZIM: {}, RTCPeerConnection: FakePC,
    ZegoUIKitPrebuilt: {
      InvitationTypeVoiceCall: 1,
      generateKitTokenForProduction: () => 'kit',
      create: () => ({
        addPlugins() {},
        setCallInvitationConfig(value) { config = value; },
        async sendCallInvitation() { return {errorInvitees: []}; },
        destroy() {},
      }),
    },
  };
  const script = fs.readFileSync('web/express_voice_call.js', 'utf8');
  vm.runInNewContext(script, {window, document, Date, setInterval: () => 1,
      clearInterval() {}, setTimeout: () => 2, clearTimeout() {}},
      {filename: 'web/express_voice_call.js'});
  const screenNode = () => nodes.filter((el) => el.id === 'express-call-screen').at(-1);
  const press = (root, act) => root.listeners.click(
      {target: {getAttribute: (k) => (k === 'data-act' ? act : ''), parentNode: null}});
  assert.equal(await window.expressWebVoiceInit(1, 'tok', 'me', 'Ana Pérez'), true);

  // Incoming: the name comes from our own data inside the invitation.
  config.onIncomingCallReceived('c1', {userName: 'Un contacto de Express'}, 1, [],
      JSON.stringify({callerName: 'Luis Rojas'}));
  let root = screenNode();
  assert.ok(root && !root.removed);
  assert.equal(root.attributes['data-phase'], 'incoming');
  assert.equal(root.querySelector('.ecs-name').textContent, 'Luis Rojas');
  assert.equal(root.querySelector('.ecs-status').textContent, 'Te está llamando');
  assert.match(root.innerHTML, /Contestar/);
  assert.match(root.innerHTML, /Rechazar/);

  // The kit leaves the caller's name empty: Express looks it up by userID.
  config.onCallInvitationEnded();
  window.expressWebVoiceResolveName = async (id) => (id === 'abc' ? 'Rosa' : '');
  config.onIncomingCallReceived('c1b', {userID: 'abc', userName: ''}, 1, [], '');
  await new Promise((resolve) => setTimeout(resolve, 0));
  assert.equal(screenNode().querySelector('.ecs-name').textContent, 'Rosa');
  window.expressWebVoiceResolveName = undefined;
  config.onIncomingCallReceived('c1', {userName: 'Un contacto de Express'}, 1, [],
      JSON.stringify({callerName: 'Luis Rojas'}));

  // Accept presses the kit's own button, then shows the in-call phase.
  const accept = makeNode('div'); accept.textContent = 'Aceptar'; kitButtons.push(accept);
  press(root, 'accept');
  assert.equal(accept.clicked, true);
  assert.equal(screenNode().attributes['data-phase'], 'active');

  // Mute switches the outgoing audio track off and back on. The kit creates
  // its connection through the (now tracked) global constructor.
  new window.RTCPeerConnection();
  press(screenNode(), 'mute');
  assert.equal(sender.track.enabled, false);
  assert.match(screenNode().innerHTML, /Activar mic\./);
  press(screenNode(), 'mute');
  assert.equal(sender.track.enabled, true);

  // The kit's own screen is the fallback when its button cannot be found.
  kitButtons.length = 0;
  config.onCallInvitationEnded();
  assert.equal(screenNode().removed, true);
  config.onIncomingCallReceived('c2', {userName: 'Marta'}, 1, [], '');
  assert.equal(screenNode().querySelector('.ecs-name').textContent, 'Marta');
  press(screenNode(), 'accept');
  assert.equal(screenNode().removed, true);
  assert.equal(nodes.filter((el) => el.id === 'express-call-screen' && !el.removed).length, 0);

  // Outgoing: "calling" phase with the peer's label, hidden when it ends.
  assert.equal(await window.expressWebVoiceSend('c3', 'peer', 'Pasajero Express', 30), true);
  root = screenNode();
  assert.equal(root.attributes['data-phase'], 'calling');
  assert.equal(root.querySelector('.ecs-name').textContent, 'Pasajero Express');
  assert.match(root.querySelector('.ecs-status').textContent, /esperando que conteste/);
  config.onOutgoingCallDeclined();
  assert.equal(root.removed, true);
});

test('Express call screen: shows "Reconectando…" on a network cut and clears it', async () => {
  const nodes = [];
  const makeNode = (tag) => {
    const slots = new Map();
    return {
      tagName: tag, id: '', className: '', innerHTML: '', textContent: '',
      attributes: {}, removed: false, listeners: {},
      setAttribute(key, val) { this.attributes[key] = val; },
      getAttribute(key) { return this.attributes[key]; },
      addEventListener(type, fn) { this.listeners[type] = fn; },
      querySelector(selector) {
        if (!slots.has(selector)) slots.set(selector, {textContent: ''});
        return slots.get(selector);
      },
      remove() { this.removed = true; },
      click() {},
      contains() { return false; },
    };
  };
  const kitButtons = [];
  const document = {
    head: {appendChild(el) { nodes.push(el); }},
    body: {appendChild(el) { nodes.push(el); }},
    createElement: makeNode,
    getElementById(id) { return nodes.find((el) => el.id === id && !el.removed); },
    querySelectorAll() { return kitButtons; },
  };
  let config;
  const window = {
    ZIM: {}, alert() {},
    ZegoUIKitPrebuilt: {
      InvitationTypeVoiceCall: 1,
      generateKitTokenForProduction: () => 'kit',
      create: () => ({
        addPlugins() {}, setCallInvitationConfig(value) { config = value; },
        async sendCallInvitation() { return {errorInvitees: []}; }, destroy() {},
      }),
    },
  };
  const timers = [];
  const script = fs.readFileSync('web/express_voice_call.js', 'utf8');
  vm.runInNewContext(script, {window, document, Date, setInterval: () => 1,
      clearInterval() {}, setTimeout: (fn) => timers.push(fn), clearTimeout() {}},
      {filename: 'web/express_voice_call.js'});
  assert.equal(await window.expressWebVoiceInit(1, 'tok', 'me', 'Ana'), true);
  const screenNode = () => nodes.filter((el) => el.id === 'express-call-screen').at(-1);
  const status = () => screenNode().querySelector('.ecs-status').textContent;
  const press = (act) => screenNode().listeners.click(
      {target: {getAttribute: (k) => (k === 'data-act' ? act : ''), parentNode: null}});

  // A cut while ringing does not show the notice.
  config.onIncomingCallReceived('r1', {userName: 'Luis'}, 1, [], '');
  window.alert('disconnect, error=1100002');
  assert.equal(status(), 'Te está llamando');

  // Active call: the cut shows it; recovery (the other user joins) clears it.
  const accept = makeNode('div'); accept.textContent = 'Aceptar'; kitButtons.push(accept);
  press('accept');
  assert.equal(status(), 'Conectando audio…');
  window.alert('disconnect, error=1100002');
  assert.equal(status(), 'Reconectando…');
  const room = config.onSetRoomConfigBeforeJoining(1);
  room.onUserJoin([{userID: 'x'}]);
  assert.equal(status(), 'En llamada');

  // Without a recovery signal it clears by itself after the wait.
  window.alert('connect not establish');
  assert.equal(status(), 'Reconectando…');
  timers.at(-1)();
  assert.equal(status(), 'En llamada');
});

test('Hang-up: leaves the room for real and closes when the other side ended', async () => {
  const nodes = [];
  const makeNode = (tag) => {
    const slots = new Map();
    return {
      tagName: tag, id: '', className: '', innerHTML: '', textContent: '',
      attributes: {}, removed: false, listeners: {},
      setAttribute(key, val) { this.attributes[key] = val; },
      getAttribute(key) { return this.attributes[key]; },
      addEventListener(type, fn) { this.listeners[type] = fn; },
      querySelector(selector) {
        if (!slots.has(selector)) slots.set(selector, {textContent: ''});
        return slots.get(selector);
      },
      remove() { this.removed = true; },
      click() {},
      contains() { return false; },
    };
  };
  const kitButtons = [];
  const document = {
    head: {appendChild(el) { nodes.push(el); }},
    body: {appendChild(el) { nodes.push(el); }},
    createElement: makeNode,
    getElementById(id) { return nodes.find((el) => el.id === id && !el.removed); },
    querySelectorAll() { return kitButtons; },
  };
  let config;
  let hangUps = 0;
  let destroys = 0;
  const events = [];
  const window = {
    ZIM: {},
    expressWebVoiceEvent: (name, detail, callID) => events.push([name, callID]),
    ZegoUIKitPrebuilt: {
      InvitationTypeVoiceCall: 1,
      generateKitTokenForProduction: () => 'kit',
      create: () => ({
        addPlugins() {}, setCallInvitationConfig(value) { config = value; },
        async sendCallInvitation() { return {errorInvitees: []}; },
        hangUp() { hangUps += 1; },
        destroy() { destroys += 1; },
      }),
    },
  };
  const intervals = [];
  const script = fs.readFileSync('web/express_voice_call.js', 'utf8');
  vm.runInNewContext(script, {window, document, Date,
      setInterval: (fn) => { intervals.push(fn); return intervals.length; },
      clearInterval() {}, clearTimeout() {},
      setTimeout: (fn, ms) => { if (ms <= 1000) fn(); return 2; }},
      {filename: 'web/express_voice_call.js'});
  assert.equal(await window.expressWebVoiceInit(1, 'tok', 'me', 'Ana'), true);
  const live = () => nodes.filter((el) => el.id === 'express-call-screen' && !el.removed);
  const press = (act) => live().at(-1).listeners.click(
      {target: {getAttribute: (k) => (k === 'data-act' ? act : ''), parentNode: null}});
  const callID = 'c_' + 'a'.repeat(32);
  const accept = makeNode('div'); accept.textContent = 'Aceptar'; kitButtons.push(accept);

  // 1) Own hang-up: the kit leaves the room (peer is told) before it is destroyed.
  config.onIncomingCallReceived(callID, {userName: 'Luis'}, 1, [], '');
  press('accept');
  assert.equal(live().length, 1);
  await press('hangup');
  await new Promise((resolve) => setImmediate(resolve));
  assert.equal(hangUps, 1);
  assert.ok(destroys >= 1);
  assert.equal(live().length, 0);
  assert.ok(events.some(([name, id]) => name === 'ended' && id === callID));

  // 2) The other side hung up: the server says "ended", this side closes by itself.
  const asked = [];
  window.expressWebVoiceCallEnded = async (id) => { asked.push(id); return asked.length >= 2; };
  const callID2 = 'c_' + 'b'.repeat(32);
  config.onIncomingCallReceived(callID2, {userName: 'Luis'}, 1, [], '');
  press('accept');
  assert.equal(live().length, 1);
  const poll = intervals.at(-1);
  await poll();
  assert.equal(live().length, 1);
  await poll();
  await new Promise((resolve) => setImmediate(resolve));
  assert.deepEqual(asked, [callID2, callID2]);
  assert.equal(live().length, 0);
  assert.ok(events.some(([name, id]) => name === 'ended' && id === callID2));
});

test('Ring tones: ring while incoming, ring-back while calling, silence otherwise', async () => {
  const nodes = [];
  const makeNode = (tag) => {
    const slots = new Map();
    return {
      tagName: tag, id: '', className: '', innerHTML: '', textContent: '',
      attributes: {}, removed: false, listeners: {},
      setAttribute(key, val) { this.attributes[key] = val; },
      getAttribute(key) { return this.attributes[key]; },
      addEventListener(type, fn) { this.listeners[type] = fn; },
      querySelector(selector) {
        if (!slots.has(selector)) slots.set(selector, {textContent: ''});
        return slots.get(selector);
      },
      remove() { this.removed = true; },
      click() {},
      contains() { return false; },
    };
  };
  const kitButtons = [];
  const docListeners = {};
  const document = {
    head: {appendChild(el) { nodes.push(el); }},
    body: {appendChild(el) { nodes.push(el); }},
    createElement: makeNode,
    addEventListener(type, fn) { docListeners[type] = fn; },
    getElementById(id) { return nodes.find((el) => el.id === id && !el.removed); },
    querySelectorAll() { return kitButtons; },
  };
  let config;
  const tones = [];
  let resumed = 0;
  class FakeAudioContext {
    constructor() { this.state = 'suspended'; this.currentTime = 0; this.destination = {}; }
    resume() { resumed += 1; this.state = 'running'; return Promise.resolve(); }
    createGain() {
      return {gain: {setValueAtTime() {}, exponentialRampToValueAtTime() {}},
          connect() {}};
    }
    createOscillator() {
      const osc = {frequency: {value: 0}, connect() {}, start() { tones.push(osc.frequency.value); }, stop() {}};
      return osc;
    }
  }
  const vibrations = [];
  const window = {
    ZIM: {}, AudioContext: FakeAudioContext,
    ZegoUIKitPrebuilt: {
      InvitationTypeVoiceCall: 1,
      generateKitTokenForProduction: () => 'kit',
      create: () => ({
        addPlugins() {}, setCallInvitationConfig(value) { config = value; },
        async sendCallInvitation() { return {errorInvitees: []}; }, destroy() {},
      }),
    },
  };
  const loops = [];
  let cleared = 0;
  const script = fs.readFileSync('web/express_voice_call.js', 'utf8');
  vm.runInNewContext(script, {window, document, Date,
      navigator: {vibrate: (p) => vibrations.push(p)},
      setInterval: (fn, ms) => { loops.push([fn, ms]); return loops.length; },
      clearInterval() { cleared += 1; }, clearTimeout() {}, setTimeout: () => 2},
      {filename: 'web/express_voice_call.js'});
  assert.equal(typeof docListeners.pointerdown, 'function');
  assert.equal(await window.expressWebVoiceInit(1, 'tok', 'me', 'Ana'), true);
  docListeners.pointerdown();
  assert.equal(resumed >= 1, true);

  // Incoming call: the three-beep ring plays and the phone vibrates.
  config.onIncomingCallReceived('r1', {userName: 'Luis'}, 1, [], '');
  assert.deepEqual(tones, [880, 660, 880]);
  assert.ok(vibrations.some((p) => Array.isArray(p)));
  assert.equal(loops.at(-1)[1], 3000);

  // Accepting silences it.
  const accept = makeNode('div'); accept.textContent = 'Aceptar'; kitButtons.push(accept);
  const before = cleared;
  const root = nodes.filter((el) => el.id === 'express-call-screen').at(-1);
  root.listeners.click({target: {getAttribute: (k) => (k === 'data-act' ? 'accept' : ''), parentNode: null}});
  assert.ok(cleared > before);
  assert.deepEqual(vibrations.at(-1), 0);

  // Outgoing call: ring-back tone for the caller, silenced when declined.
  tones.length = 0;
  assert.equal(await window.expressWebVoiceSend('c_' + 'c'.repeat(32), 'peer', 'Pasajero', 30), true);
  assert.deepEqual(tones, [425]);
  const clearedBefore = cleared;
  config.onOutgoingCallDeclined();
  assert.ok(cleared > clearedBefore);
});

test('Send: keeps retrying after re-login while the ZIM login is slow', async () => {
  const nodes = [];
  const makeNode = (tag) => {
    const slots = new Map();
    return {
      tagName: tag, id: '', className: '', innerHTML: '', textContent: '',
      attributes: {}, removed: false, listeners: {},
      setAttribute(key, val) { this.attributes[key] = val; },
      getAttribute(key) { return this.attributes[key]; },
      addEventListener(type, fn) { this.listeners[type] = fn; },
      querySelector(selector) {
        if (!slots.has(selector)) slots.set(selector, {textContent: ''});
        return slots.get(selector);
      },
      remove() { this.removed = true; }, click() {}, contains() { return false; },
    };
  };
  const document = {
    head: {appendChild(el) { nodes.push(el); }},
    body: {appendChild(el) { nodes.push(el); }},
    createElement: makeNode,
    getElementById(id) { return nodes.find((el) => el.id === id && !el.removed); },
    querySelectorAll() { return []; },
  };
  let attempts = 0;
  let failUntil = 6; // 4 first-round attempts + 2 after the re-login fail
  const window = {
    ZIM: {},
    ZegoUIKitPrebuilt: {
      InvitationTypeVoiceCall: 1,
      generateKitTokenForProduction: () => 'kit',
      create: () => ({
        addPlugins() {}, setCallInvitationConfig() {},
        async sendCallInvitation() {
          attempts += 1;
          if (attempts <= failUntil) {
            throw {code: 6000121, message: 'User is not logged in'};
          }
          return {errorInvitees: []};
        },
        destroy() {},
      }),
    },
  };
  const script = fs.readFileSync('web/express_voice_call.js', 'utf8');
  vm.runInNewContext(script, {window, document, Date, setInterval: () => 1,
      clearInterval() {}, clearTimeout() {}, setTimeout: (fn) => { fn(); return 2; }},
      {filename: 'web/express_voice_call.js'});
  assert.equal(await window.expressWebVoiceInit(1, 'tok', 'me', 'Ana'), true);
  const callID = 'c_' + 'd'.repeat(32);
  // Slow login: succeeds on the third attempt after the re-login.
  assert.equal(await window.expressWebVoiceSend(callID, 'peer', 'Luis', 30), true);
  assert.equal(attempts, 7);

  // Never logs in: still fails with the same error in the end.
  attempts = 0; failUntil = 1000;
  await assert.rejects(() => window.expressWebVoiceSend(callID, 'peer', 'Luis', 30),
      /voice_zim_not_connected/);
});

test('Cancel while ringing: one tap, no kit page left and the invitation cancelled', async () => {
  const nodes = [];
  const makeNode = (tag) => ({
    tagName: tag, id: '', className: '', innerHTML: '', textContent: '',
    attributes: {}, removed: false, listeners: {}, slots: {},
    setAttribute(key, val) { this.attributes[key] = val; },
    getAttribute(key) { return this.attributes[key]; },
    addEventListener(type, fn) { this.listeners[type] = fn; },
    querySelector(sel) { return (this.slots[sel] ||= {textContent: ''}); },
    remove() { this.removed = true; },
    click() {}, contains() { return false; },
  });
  const document = {
    head: {appendChild(el) { nodes.push(el); }},
    body: {appendChild(el) { nodes.push(el); }},
    createElement: makeNode,
    getElementById(id) { return nodes.find((el) => el.id === id && !el.removed); },
    querySelectorAll() { return []; },
  };
  let config; let cancelled = 0; let destroyed = 0; let early = false;
  const events = [];
  const window = {
    ZIM: {},
    expressWebVoiceEvent: (name, _, id) => events.push(name + ':' + id),
    ZegoUIKitPrebuilt: {
      InvitationTypeVoiceCall: 1,
      generateKitTokenForProduction: () => 'kit',
      create: () => ({
        addPlugins() {},
        setCallInvitationConfig(value) { config = {...config, ...value}; },
        async sendCallInvitation() {
          if (early) press('cancel');
          config.onWaitingPageWhenSending(1, [], () => {
            cancelled++; config.onCallInvitationEnded('Canceled', '');
          });
          return {errorInvitees: []};
        },
        destroy() { destroyed++; },
      }),
    },
  };
  const script = fs.readFileSync('web/express_voice_call.js', 'utf8');
  vm.runInNewContext(script, {window, document, Date, setInterval: () => 1,
      clearInterval() {}, setTimeout: () => 2, clearTimeout() {}},
      {filename: 'web/express_voice_call.js'});
  const live = () => nodes.filter((el) => el.id === 'express-call-screen' && !el.removed);
  const press = (act) => live().at(-1).listeners.click(
      {target: {getAttribute: (k) => (k === 'data-act' ? act : ''), parentNode: null}});
  await window.expressWebVoiceInit(1, 'tok', 'me', 'Ana');

  await window.expressWebVoiceSend('call-1', 'peer', 'Luis', 30, '', '');
  assert.equal(config.enableCustomCallInvitationWaitingPage, true);
  assert.equal(live().length, 1);
  press('cancel');
  assert.equal(live().length, 0);
  assert.equal(cancelled, 1);
  assert.equal(destroyed, 0); // stays signed in for the next call
  assert.equal(events[0], 'cancelled:call-1');

  // Tapped before the invitation left: cancelled as soon as it does.
  early = true;
  await window.expressWebVoiceSend('call-2', 'peer', 'Luis', 30, '', '');
  assert.equal(cancelled, 2);
  assert.equal(live().length, 0);
});
