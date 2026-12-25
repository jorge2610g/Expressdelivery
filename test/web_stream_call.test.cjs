// DOM mínimo + librería de Stream simulada. Sin claves ni red.
const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');

const tick = async () => {
  for (let i = 0; i < 20; i++) await new Promise((r) => setImmediate(r));
};

function subject(value) {
  const listeners = new Set();
  return {
    subscribe(next) {
      listeners.add(next); next(value);
      return {unsubscribe: () => listeners.delete(next)};
    },
    next(v) { value = v; for (const fn of [...listeners]) fn(v); },
  };
}

function makeSdk(log, options = {}) {
  const sdk = {clients: []};
  class FakeCall {
    constructor(type, id) {
      this.type = type; this.id = id; this.ringing = false;
      this.state = {callingState: 'idle',
        remoteParticipants$: subject([]), callingState$: subject('idle')};
      const note = (op) => log.push(id + ':' + op);
      this.camera = {disable: async () => note('camera.disable')};
      this.microphone = {
        enable: async () => {
          if (options.micDenied) throw new Error('NotAllowedError');
          note('mic.enable');
        },
        disable: async () => note('mic.disable'),
      };
      this.get = async () => note('get');
      this.join = async () => { note('join'); this.state.callingState = 'joined'; };
      this.accept = async () => note('accept');
      this.reject = async (reason) => note('reject:' + reason);
      this.leave = async (args) => {
        note('leave' + (args && args.reject ? ':reject:' + args.reason : ''));
        this.state.callingState = 'left';
      };
      this.endCall = async () => note('endCall');
      this.bindAudioElement = (element, sessionId) => {
        note('bind:' + sessionId);
        return () => note('unbind:' + sessionId);
      };
    }
  }
  sdk.StreamVideoClient = class {
    constructor(args) {
      this.args = args; this.handlers = {}; this.calls = new Map();
      sdk.clients.push(this);
    }
    on(name, fn) {
      this.handlers[name] = fn;
      return () => { delete this.handlers[name]; };
    }
    async connectUser(user, token) { this.user = user; this.token = await token(); }
    async disconnectUser() { log.push('disconnect'); }
    call(type, id) {
      if (!this.calls.has(id)) this.calls.set(id, new FakeCall(type, id));
      return this.calls.get(id);
    }
    ring(id, {by = 'peer', name = 'Carlos'} = {}) {
      const call = this.call('default', id);
      call.ringing = true; call.state.callingState = 'ringing';
      this.emit('call.ring', {call_cid: 'default:' + id, call: {
        type: 'default', id, created_by: {id: by}, custom: {callerName: name}}});
      return call;
    }
    emit(name, event) { if (this.handlers[name]) this.handlers[name](event); }
  };
  return sdk;
}

function harness(options = {}) {
  const nodes = [];
  const kitButtons = [];
  const makeNode = (tag) => {
    const slots = new Map();
    return {
      tagName: tag, id: '', className: '', innerHTML: '', textContent: '',
      attributes: {}, removed: false, listeners: {},
      setAttribute(key, val) { this.attributes[key] = val; },
      getAttribute(key) { return this.attributes[key]; },
      addEventListener(type, fn) { this.listeners[type] = fn; },
      appendChild() {},
      querySelector(selector) {
        if (!slots.has(selector)) slots.set(selector, {textContent: ''});
        return slots.get(selector);
      },
      remove() { this.removed = true; },
      click() { this.clicked = true; },
      contains() { return false; },
    };
  };
  const document = {
    head: {appendChild(el) { nodes.push(el); }},
    body: {appendChild(el) { nodes.push(el); }},
    createElement: makeNode,
    getElementById(id) { return nodes.find((el) => el.id === id && !el.removed); },
    querySelectorAll(selector) {
      if (selector === 'audio,video') {
        return nodes.filter((el) => el.tagName === 'audio' && !el.removed);
      }
      return kitButtons;
    },
  };
  const log = [];
  const events = [];
  const timers = [];
  let loads = 0;
  const sdk = makeSdk(log, options);
  const window = {
    expressStreamSdkLoader: async () => { loads++; return sdk; },
    expressWebVoiceEvent: (name, detail, callID) =>
        events.push([name, detail, callID].join('|')),
  };
  const context = {
    window, document, Date, Promise,
    setTimeout: (fn, ms) => timers.push({fn, ms, live: true}),
    clearTimeout: (id) => { if (timers[id - 1]) timers[id - 1].live = false; },
    setInterval: () => 1, clearInterval: () => {},
  };
  vm.createContext(context);
  for (const file of ['web/express_voice_call.js', 'web/express_stream_call.js']) {
    vm.runInContext(fs.readFileSync(file, 'utf8'), context, {filename: file});
  }
  const screen = () => nodes.filter(
      (el) => el.id === 'express-call-screen' && !el.removed).at(-1);
  const tap = async (act) => {
    screen().listeners.click({target: {getAttribute: () => act}});
    await tick();
  };
  const fire = async (ms) => {
    for (const t of timers.filter((x) => x.live && x.ms === ms)) {
      t.live = false; t.fn();
    }
    await tick();
  };
  const connect = () => window.expressStreamVoiceInit('key', 'tok', 'me', 'Ana');
  return {window, log, events, nodes, kitButtons, sdk, screen, tap, fire, connect,
    client: () => sdk.clients.at(-1), loads: () => loads};
}

test('Stream: llamada saliente contestada, silenciada y colgada', async () => {
  const h = harness();
  assert.equal(await h.connect(), true);
  assert.equal(await h.connect(), true); // Idempotente para la misma persona.
  assert.equal(h.sdk.clients.length, 1);
  assert.equal(await h.window.expressStreamVoiceStart('default', 'c_1', 'Carlos'), true);
  assert.deepEqual(h.log, ['c_1:get', 'c_1:camera.disable', 'c_1:mic.enable', 'c_1:join']);
  assert.equal(h.screen().attributes['data-phase'], 'calling');
  assert.match(h.screen().innerHTML, /Cancelar llamada/);

  h.client().emit('call.accepted', {call_cid: 'default:c_1', user: {id: 'peer'}});
  const call = h.client().call('default', 'c_1');
  call.state.remoteParticipants$.next([{sessionId: 's1'}]);
  assert.equal(h.screen().attributes['data-phase'], 'active');
  assert.equal(h.screen().querySelector('.ecs-status').textContent, 'En llamada');
  assert.ok(h.log.includes('c_1:bind:s1'));
  const audio = h.nodes.find((el) => el.tagName === 'audio');
  assert.equal(audio.autoplay, true);

  call.state.callingState$.next('reconnecting');
  assert.equal(h.screen().querySelector('.ecs-status').textContent, 'Reconectando…');
  call.state.callingState$.next('joined');
  await h.tap('mute');
  assert.ok(h.log.includes('c_1:mic.disable'));
  assert.match(h.screen().innerHTML, /Activar mic\./);

  await h.tap('hangup');
  assert.equal(h.screen(), undefined);
  assert.equal(audio.removed, true);
  assert.ok(h.log.includes('c_1:endCall') && h.log.includes('c_1:leave'));
  h.client().emit('call.ended', {call_cid: 'default:c_1'});
  assert.deepEqual(h.events,
      ['accepted||c_1', 'network|stream_reconnecting|c_1', 'ended||c_1']);
});

test('Stream: entrante aceptada y colgada por la otra persona', async () => {
  const h = harness();
  await h.connect();
  const call = h.client().ring('c_2');
  assert.equal(h.screen().attributes['data-phase'], 'incoming');
  assert.equal(h.screen().querySelector('.ecs-name').textContent, 'Carlos');
  await h.tap('accept');
  assert.ok(h.log.includes('c_2:join'));
  assert.ok(!h.log.includes('c_2:accept')); // join() ya acepta.
  call.state.remoteParticipants$.next([{sessionId: 's9'}]);
  h.client().emit('call.session_participant_left',
      {call_cid: 'default:c_2', participant: {user: {id: 'peer'}}});
  await tick();
  assert.equal(h.screen(), undefined);
  assert.deepEqual(h.events, ['accepted||c_2', 'ended||c_2']);
  // Queda libre para otra llamada.
  h.client().ring('c_3');
  assert.equal(h.screen().attributes['data-phase'], 'incoming');
});

test('Stream: entrante rechazada', async () => {
  const h = harness();
  await h.connect();
  h.client().ring('c_4');
  await h.tap('decline');
  assert.ok(h.log.includes('c_4:leave:reject:decline'));
  assert.equal(h.screen(), undefined);
  assert.deepEqual(h.events, ['declined||c_4']);
});

test('Stream: cancelada por quien llama (los dos lados) y sin respuesta', async () => {
  const h = harness();
  await h.connect();
  await h.window.expressStreamVoiceStart('default', 'c_5', 'Carlos');
  await h.tap('cancel');
  assert.ok(h.log.includes('c_5:reject:cancel') && h.log.includes('c_5:leave'));
  assert.equal(h.screen(), undefined);

  h.client().ring('c_6');
  h.client().emit('call.rejected',
      {call_cid: 'default:c_6', user: {id: 'peer'}, reason: 'cancel'});
  await tick();
  assert.equal(h.screen(), undefined);

  await h.window.expressStreamVoiceStart('default', 'c_7', 'Carlos');
  await h.fire(30000);
  assert.ok(h.log.includes('c_7:reject:timeout'));
  assert.deepEqual(h.events, ['cancelled||c_5', 'cancelled||c_6', 'missed||c_7']);
});

test('Stream: ocupada', async () => {
  const h = harness();
  await h.connect();
  await h.window.expressStreamVoiceStart('default', 'c_8', 'Carlos');
  h.client().ring('c_9', {by: 'other'});
  await tick();
  assert.ok(h.log.includes('c_9:reject:busy'));
  assert.equal(h.screen().attributes['data-phase'], 'calling');
  h.client().emit('call.rejected',
      {call_cid: 'default:c_8', user: {id: 'peer'}, reason: 'busy'});
  await tick();
  assert.equal(h.screen(), undefined);
  assert.deepEqual(h.events, ['declined|busy|c_8']);
});

test('Stream: micrófono denegado cierra la llamada', async () => {
  const h = harness({micDenied: true});
  await h.connect();
  await assert.rejects(
      h.window.expressStreamVoiceStart('default', 'c_10', 'Carlos'),
      /voice_microphone_denied/);
  assert.ok(h.log.includes('c_10:reject:cancel'));
  assert.equal(h.screen(), undefined);
  assert.deepEqual(h.events, []);

  h.client().ring('c_11');
  await h.tap('accept');
  assert.ok(h.log.includes('c_11:leave:reject:decline') ||
      h.log.includes('c_11:reject:decline'));
  assert.deepEqual(h.events, ['declined||c_11']);
});

test('Sin Stream, la pantalla sigue pulsando los botones de ZEGO', async () => {
  const h = harness();
  assert.equal(h.loads(), 0); // La librería de Stream no se descarga sola.
  let pressed = 0;
  h.kitButtons.push({textContent: 'Decline', click: () => pressed++});
  const ui = h.window.expressCallUi;
  ui.open('incoming', 'Carlos', 'z_1');
  await h.tap('decline');
  assert.equal(pressed, 1);
  assert.deepEqual(h.events, ['declined||z_1']);
  h.window.expressStreamVoiceRelease();
  await tick();
  assert.equal(h.loads(), 0);
  assert.ok(!h.log.includes('disconnect'));
});
