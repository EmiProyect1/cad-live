// Servidor de la fase 0: bloqueos y reenvío de transformaciones, todo en memoria.
import http from 'node:http';
import https from 'node:https';
import { WebSocketServer, WebSocket } from 'ws';
import { parseMessage } from './validate.js';
import { createLocks } from './locks.js';

export const PALETTE = ['#e6194b', '#3cb44b', '#4363d8', '#f58231', '#911eb4', '#42d4f4', '#f032e6', '#9a6324'];
const MAX_MSGS_PER_SEC = 100;

export async function startServer({
  port = 0, tls = null, graceMs = 60000, heartbeatMs = 15000, helloTimeoutMs = 10000, maxObjects = 100000,
} = {}) {
  const httpServer = tls ? https.createServer(tls) : http.createServer();
  const wss = new WebSocketServer({ server: httpServer, maxPayload: 64 * 1024 });
  const users = new Map(); // clientId -> { ws, name, color, timer }
  const objects = new Map(); // guid -> transform
  const locks = createLocks();
  let nextColor = 0;

  const send = (ws, obj) => ws?.readyState === WebSocket.OPEN && ws.send(JSON.stringify(obj));
  const broadcast = (obj, exceptId = null) => {
    for (const [id, u] of users) if (id !== exceptId) send(u.ws, obj);
  };
  const userList = () => [...users].filter(([, u]) => u.ws)
    .map(([id, u]) => ({ id, name: u.name, color: u.color }));

  const handlers = {
    hello(ws, me, m) {
      if (me) return send(ws, { t: 'error', error: 'hello repetido' });
      let u = users.get(m.clientId);
      if (u) {
        clearTimeout(u.timer);
        u.timer = null;
        if (u.ws && u.ws !== ws) u.ws.close(1000, 'reemplazada por una conexión nueva');
        Object.assign(u, { ws, name: m.name });
      } else {
        u = { ws, name: m.name, color: PALETTE[nextColor++ % PALETTE.length], timer: null };
        users.set(m.clientId, u);
      }
      send(ws, {
        t: 'welcome',
        you: { id: m.clientId, color: u.color },
        users: userList(),
        locks: locks.all(),
        objects: [...objects].map(([guid, transform]) => ({ guid, transform })),
      });
      broadcast({ t: 'users', users: userList() }, m.clientId);
      return m.clientId;
    },
    'lock.req'(ws, me, m) {
      const result = locks.request(me, m.guids);
      send(ws, { t: 'lock.state', locks: result });
      const granted = result.filter((l) => l.owner === me);
      if (granted.length) broadcast({ t: 'lock.state', locks: granted }, me);
    },
    'lock.release'(ws, me, m) {
      const released = locks.release(me, m.guids);
      if (released.length) broadcast({ t: 'lock.state', locks: released.map((guid) => ({ guid, owner: null })) });
    },
    op(ws, me, m) {
      const accepted = [];
      const rejected = [];
      for (const c of m.changes) {
        const owner = locks.ownerOf(c.guid);
        // Tope de objetos: GUIDs inventados sin fin no deben llenar la memoria del servidor.
        const full = !objects.has(c.guid) && objects.size >= maxObjects;
        if ((owner && owner !== me) || full) rejected.push(c.guid);
        else {
          objects.set(c.guid, c.transform);
          accepted.push({ guid: c.guid, transform: c.transform });
        }
      }
      if (accepted.length) broadcast({ t: 'op', from: me, changes: accepted });
      if (rejected.length) send(ws, { t: 'reject', guids: rejected });
    },
  };

  // Latido: una laptop dormida o una red caída no avisan con un cierre; sin pong, se corta.
  const alive = new WeakSet();
  const heartbeat = setInterval(() => {
    for (const ws of wss.clients) {
      if (!alive.delete(ws)) ws.terminate();
      else ws.ping();
    }
  }, heartbeatMs);

  wss.on('connection', (ws) => {
    let me = null;
    alive.add(ws);
    // Quien no se presenta a tiempo solo ocupa una conexión.
    const helloTimer = setTimeout(() => { if (!me) ws.close(1008, 'falta hello'); }, helloTimeoutMs);
    ws.on('pong', () => alive.add(ws));
    let windowStart = Date.now();
    let count = 0;

    // Sin este listener, un mensaje gigante (1009) tumba todo el proceso.
    ws.on('error', () => {});

    ws.on('message', (raw) => {
      const now = Date.now();
      if (now - windowStart >= 1000) { windowStart = now; count = 0; }
      if (++count > MAX_MSGS_PER_SEC) return ws.close(1008, 'demasiados mensajes');

      const r = parseMessage(raw);
      if (!r.ok) return send(ws, { t: 'error', error: r.error });
      if (!me && r.msg.t !== 'hello') return send(ws, { t: 'error', error: 'falta hello' });
      try {
        const result = handlers[r.msg.t](ws, me, r.msg);
        if (r.msg.t === 'hello' && result) me = result;
      } catch (err) {
        // Un error al atender a un cliente no debe tumbar la sesión de todos.
        console.error('error atendiendo mensaje:', err);
        send(ws, { t: 'error', error: 'error interno' });
      }
    });

    ws.on('close', () => {
      clearTimeout(helloTimer);
      const u = me && users.get(me);
      if (!u || u.ws !== ws) return; // ya la reemplazó una conexión nueva
      u.ws = null;
      broadcast({ t: 'users', users: userList() });
      const id = me;
      u.timer = setTimeout(() => {
        users.delete(id);
        const released = locks.releaseAll(id);
        if (released.length) broadcast({ t: 'lock.state', locks: released.map((guid) => ({ guid, owner: null })) });
      }, graceMs);
    });
  });

  await new Promise((res) => httpServer.listen(port, res));

  return {
    port: httpServer.address().port,
    async close() {
      clearInterval(heartbeat);
      for (const u of users.values()) clearTimeout(u.timer);
      for (const ws of wss.clients) ws.terminate();
      await new Promise((res) => wss.close(() => httpServer.close(() => res())));
    },
  };
}
