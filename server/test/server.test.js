import { test, beforeEach, afterEach } from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { setTimeout as sleep } from 'node:timers/promises';
import WebSocket from 'ws';
import { startServer } from '../src/server.js';

const ID = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];
const MOVED = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 10, 20, 0, 1];
let srv;
const clients = [];

beforeEach(async () => { srv = await startServer({ port: 0, graceMs: 200, heartbeatMs: 100 }); });
afterEach(async () => { clients.forEach((c) => c.ws.terminate()); clients.length = 0; await srv.close(); });

// Cliente de prueba: guarda todo lo que llega y permite esperar por tipo.
function connect(opts = {}) {
  const ws = new WebSocket(`ws://127.0.0.1:${srv.port}`, opts);
  const inbox = [];
  const c = { ws, inbox };
  c.closed = new Promise((res) => ws.on('close', (code) => res(code)));
  ws.on('message', (d) => inbox.push(JSON.parse(d)));
  ws.on('error', () => {});
  c.send = (o) => ws.send(typeof o === 'string' ? o : JSON.stringify(o));
  c.next = async (t, ms = 1000) => {
    for (const end = Date.now() + ms; Date.now() < end; await sleep(5)) {
      const i = inbox.findIndex((m) => m.t === t);
      if (i >= 0) return inbox.splice(i, 1)[0];
    }
    throw new Error(`no llegó ${t}`);
  };
  c.none = async (t, ms = 150) => {
    await sleep(ms);
    assert.equal(inbox.some((m) => m.t === t), false, `llegó ${t} y no debía`);
  };
  clients.push(c);
  return new Promise((res) => ws.on('open', () => res(c)));
}

async function join(name, clientId = randomUUID(), opts = {}) {
  const c = await connect(opts);
  c.send({ t: 'hello', clientId, name });
  c.welcome = await c.next('welcome');
  c.id = c.welcome.you.id;
  return c;
}

test('welcome con color de la paleta y aviso de usuarios', async () => {
  const a = await join('Ana');
  assert.equal(a.welcome.you.color, '#e6194b');
  const b = await join('Beto');
  assert.equal(b.welcome.you.color, '#3cb44b');
  const u = await a.next('users');
  assert.deepEqual(u.users.map((x) => x.name).sort(), ['Ana', 'Beto']);
});

test('bloqueo: el primero obtiene, el segundo ve al dueño y el dueño no recibe nada', async () => {
  const a = await join('Ana');
  const b = await join('Beto');
  const g1 = randomUUID();
  a.send({ t: 'lock.req', guids: [g1] });
  assert.deepEqual((await a.next('lock.state')).locks, [{ guid: g1, owner: a.id }]);
  assert.deepEqual((await b.next('lock.state')).locks, [{ guid: g1, owner: a.id }]);
  b.send({ t: 'lock.req', guids: [g1] });
  assert.deepEqual((await b.next('lock.state')).locks, [{ guid: g1, owner: a.id }]);
  await a.none('lock.state');
});

test('liberar avisa a todos con owner null', async () => {
  const a = await join('Ana');
  const b = await join('Beto');
  const g1 = randomUUID();
  a.send({ t: 'lock.req', guids: [g1] });
  await b.next('lock.state');
  a.send({ t: 'lock.release', guids: [g1] });
  assert.deepEqual((await b.next('lock.state')).locks, [{ guid: g1, owner: null }]);
});

test('op aceptado llega a todos, incluido quien lo envió', async () => {
  const a = await join('Ana');
  const b = await join('Beto');
  const g1 = randomUUID();
  a.send({ t: 'op', changes: [{ guid: g1, transform: MOVED }] });
  for (const c of [a, b]) {
    const m = await c.next('op');
    assert.equal(m.from, a.id);
    assert.deepEqual(m.changes, [{ guid: g1, transform: MOVED }]);
  }
});

test('op sobre objeto bloqueado por otro: reject al que envía y nada a terceros', async () => {
  const a = await join('Ana');
  const b = await join('Beto');
  const c = await join('Caro');
  const g1 = randomUUID();
  a.send({ t: 'lock.req', guids: [g1] });
  await c.next('lock.state');
  b.send({ t: 'op', changes: [{ guid: g1, transform: MOVED }] });
  assert.deepEqual((await b.next('reject')).guids, [g1]);
  await c.none('op');
});

test('quien entra tarde recibe objetos y bloqueos actuales', async () => {
  const a = await join('Ana');
  const g1 = randomUUID();
  a.send({ t: 'lock.req', guids: [g1] });
  await a.next('lock.state');
  a.send({ t: 'op', changes: [{ guid: g1, transform: MOVED }] });
  await a.next('op');
  const c = await join('Caro');
  assert.deepEqual(c.welcome.objects, [{ guid: g1, transform: MOVED }]);
  assert.deepEqual(c.welcome.locks, [{ guid: g1, owner: a.id }]);
});

test('al terminar la gracia se liberan los bloqueos del desconectado', async () => {
  const a = await join('Ana');
  const b = await join('Beto');
  const g1 = randomUUID();
  a.send({ t: 'lock.req', guids: [g1] });
  await b.next('lock.state');
  a.ws.close();
  assert.deepEqual((await b.next('lock.state', 1000)).locks, [{ guid: g1, owner: null }]);
});

test('reconexión dentro de la gracia conserva los bloqueos', async () => {
  const cid = randomUUID();
  const a = await join('Ana', cid);
  const b = await join('Beto');
  const g1 = randomUUID();
  a.send({ t: 'lock.req', guids: [g1] });
  await b.next('lock.state');
  a.ws.close();
  const a2 = await join('Ana', cid);
  assert.equal(a2.id, a.id);
  assert.equal(a2.welcome.you.color, a.welcome.you.color);
  assert.deepEqual(a2.welcome.locks, [{ guid: g1, owner: a.id }]);
  await b.none('lock.state', 400);
});

test('conexión medio abierta (no responde ping): se corta y sus bloqueos se liberan', async () => {
  const a = await join('Ana', randomUUID(), { autoPong: false }); // como una laptop dormida
  const b = await join('Beto');
  const g1 = randomUUID();
  a.send({ t: 'lock.req', guids: [g1] });
  await b.next('lock.state');
  assert.deepEqual((await b.next('lock.state', 2000)).locks, [{ guid: g1, owner: null }]);
});

test('un cliente que responde ping sigue conectado', async () => {
  const a = await join('Ana');
  await sleep(450);
  assert.equal(a.ws.readyState, WebSocket.OPEN);
});

test('mensaje inválido: error y la conexión sigue abierta', async () => {
  const a = await join('Ana');
  a.send({ t: 'zzz' });
  assert.match((await a.next('error')).error, /desconocido/);
  a.send({ t: 'lock.req', guids: [randomUUID()] });
  await a.next('lock.state');
});

test('mensaje antes de hello: error "falta hello"', async () => {
  const c = await connect();
  c.send({ t: 'lock.req', guids: [randomUUID()] });
  assert.equal((await c.next('error')).error, 'falta hello');
});

test('mensaje de 70 KiB cierra con 1009', async () => {
  const a = await join('Ana');
  a.send('x'.repeat(70 * 1024));
  assert.equal(await a.closed, 1009);
});

test('más de 100 mensajes por segundo cierra con 1008', async () => {
  const a = await join('Ana');
  const g = randomUUID();
  for (let i = 0; i < 150; i++) a.send({ t: 'lock.req', guids: [g] });
  assert.equal(await a.closed, 1008);
});

test('seleccionar 500 objetos: un solo lock.state con 500 entradas', async () => {
  const a = await join('Ana');
  const guids = Array.from({ length: 500 }, () => randomUUID());
  a.send({ t: 'lock.req', guids });
  assert.equal((await a.next('lock.state')).locks.length, 500);
});

test('conexión que no manda hello a tiempo se cierra con 1008', async () => {
  await srv.close();
  srv = await startServer({ port: 0, helloTimeoutMs: 100 });
  const c = await connect();
  assert.equal(await Promise.race([c.closed, sleep(1000).then(() => 'sigue abierta')]), 1008);
});

test('quien sí manda hello no se cierra por el plazo', async () => {
  await srv.close();
  srv = await startServer({ port: 0, helloTimeoutMs: 100 });
  const a = await join('Ana');
  await sleep(200);
  assert.equal(a.ws.readyState, WebSocket.OPEN);
});

test('al llegar al tope de objetos, los GUID nuevos se rechazan y los conocidos se aceptan', async () => {
  await srv.close();
  srv = await startServer({ port: 0, maxObjects: 2 });
  const a = await join('Ana');
  const [g1, g2, g3] = [randomUUID(), randomUUID(), randomUUID()];
  a.send({ t: 'op', changes: [g1, g2].map((guid) => ({ guid, transform: ID })) });
  await a.next('op');
  a.send({ t: 'op', changes: [{ guid: g3, transform: ID }, { guid: g1, transform: MOVED }] });
  assert.deepEqual((await a.next('reject')).guids, [g3]);
  assert.deepEqual((await a.next('op')).changes, [{ guid: g1, transform: MOVED }]);
});
