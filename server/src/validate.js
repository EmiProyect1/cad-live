// Valida cada mensaje que llega por WebSocket. Todo lo que no encaja se rechaza.
export const MAX_BATCH = 1000;

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;
const isUuid = (v) => typeof v === 'string' && UUID.test(v);
const isBatch = (v) => Array.isArray(v) && v.length >= 1 && v.length <= MAX_BATCH;
const isTransform = (v) => Array.isArray(v) && v.length === 16 && v.every(Number.isFinite);
const isGuids = (v) => isBatch(v) && v.every(isUuid);

const rules = {
  hello: (m) => isUuid(m.clientId) && typeof m.name === 'string' &&
    m.name.length >= 1 && m.name.length <= 40,
  'lock.req': (m) => isGuids(m.guids),
  'lock.release': (m) => isGuids(m.guids),
  op: (m) => isBatch(m.changes) &&
    m.changes.every((c) => c && isUuid(c.guid) && isTransform(c.transform)),
};

export function parseMessage(raw) {
  let msg;
  try {
    msg = JSON.parse(raw.toString());
  } catch {
    return { ok: false, error: 'JSON inválido' };
  }
  if (!msg || typeof msg !== 'object' || Array.isArray(msg)) {
    return { ok: false, error: 'el mensaje debe ser un objeto' };
  }
  // hasOwn: "__proto__" o "constructor" no deben resolver a métodos heredados.
  const rule = typeof msg.t === 'string' && Object.hasOwn(rules, msg.t) ? rules[msg.t] : null;
  if (!rule) return { ok: false, error: `tipo de mensaje desconocido: ${typeof msg.t === 'string' ? msg.t.slice(0, 40) : typeof msg.t}` };
  if (!rule(msg)) return { ok: false, error: `mensaje ${msg.t} con formato inválido` };
  return { ok: true, msg };
}
