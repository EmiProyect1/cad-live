// Pruebas del panel (panel.js) con un DOM y un WebSocket falsos. Ejecutar: node --test sketchup/test/
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const SRC = readFileSync(new URL('../cad_live/ui/panel.js', import.meta.url), 'utf8');
const tick = () => new Promise((r) => setImmediate(r));

function setup() {
  const sockets = [];
  class FakeWS {
    static OPEN = 1;
    constructor(url) { Object.assign(this, { url, readyState: 0, sent: [] }); sockets.push(this); }
    send(d) {
      if (this.readyState !== 1) throw new Error('socket no abierto');
      this.sent.push(JSON.parse(d));
    }
    close() { this.readyState = 3; queueMicrotask(() => this.onclose?.()); } // como Chromium: asíncrono
    open() { this.readyState = 1; this.onopen?.(); }
  }
  const els = {};
  const el = (id) => (els[id] ??= { value: '', textContent: '', replaceChildren() {} });
  const timers = [];
  const window = { addEventListener() {} };
  const ctx = {
    window,
    document: { getElementById: el, createElement: () => ({ style: {}, append() {} }), createTextNode: (t) => t },
    WebSocket: FakeWS,
    sketchup: new Proxy({}, { get: () => () => {} }),
    setTimeout: (fn) => timers.push(fn),
    clearTimeout() {},
  };
  vm.createContext(ctx);
  vm.runInContext(SRC, ctx);
  window.cadLive.init({ clientId: 'c-1', url: 'ws://a', name: 'Ana' });
  return { cadLive: window.cadLive, sockets, els, timers };
}

test('pulsar Conectar estando conectado: la conexión nueva manda hello y queda activa', async () => {
  const { cadLive, sockets, els, timers } = setup();
  els.connect.onclick();
  sockets[0].open();
  els.connect.onclick();
  await tick();
  assert.doesNotThrow(() => sockets[1].open());
  assert.equal(sockets[1].sent[0].t, 'hello');
  cadLive.send({ t: 'lock.req', guids: [] });
  assert.equal(sockets[1].sent.at(-1).t, 'lock.req');
  assert.equal(timers.length, 0, 'no debe programar reintentos por la conexión vieja');
});

test('corregir la URL mientras conecta: los reintentos usan la URL nueva', async () => {
  const { sockets, els, timers } = setup();
  els.connect.onclick(); // ws://a, nunca abre
  els.url.value = 'ws://b';
  els.connect.onclick();
  await tick();
  sockets[1].close(); // el servidor b se cae
  await tick();
  assert.equal(timers.length, 1);
  timers[0]();
  assert.deepEqual(sockets.slice(1).map((s) => s.url), ['ws://b', 'ws://b']);
});

test('el panel muestra cuántos objetos se sincronizan y avisa si no hay ninguno', () => {
  const { cadLive, sockets, els } = setup();
  els.connect.onclick();
  sockets[0].open();
  sockets[0].onmessage({ data: JSON.stringify({ t: 'welcome', you: { id: 'c-1' }, users: [] }) });
  cadLive.synced(3);
  assert.match(els.status.textContent, /Conectado.*3 objetos/);
  cadLive.synced(0);
  assert.match(els.status.textContent, /Preparar modelo compartido/);
});
