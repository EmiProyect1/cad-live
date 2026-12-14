import { test } from 'node:test';
import assert from 'node:assert/strict';
import { parseMessage, MAX_BATCH } from '../src/validate.js';

const G = 'a1b2c3d4-e5f6-4a7b-8c9d-0e1f2a3b4c5d';
const ID = [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];
const p = (o) => parseMessage(JSON.stringify(o));
const guids = (n) => Array.from({ length: n }, (_, i) =>
  `00000000-0000-4000-8000-${String(i).padStart(12, '0')}`);

test('hello válido', () => {
  assert.equal(p({ t: 'hello', clientId: G, name: 'Ana' }).ok, true);
});

test('hello: nombre vacío o de 41 caracteres se rechaza', () => {
  assert.equal(p({ t: 'hello', clientId: G, name: '' }).ok, false);
  assert.equal(p({ t: 'hello', clientId: G, name: 'x'.repeat(41) }).ok, false);
  assert.equal(p({ t: 'hello', clientId: G, name: 'x'.repeat(40) }).ok, true);
});

test('hello: clientId que no es UUID se rechaza', () => {
  assert.equal(p({ t: 'hello', clientId: 'abc', name: 'Ana' }).ok, false);
});

test('lock.req: 0 o más de MAX_BATCH guids se rechaza, MAX_BATCH se acepta', () => {
  assert.equal(MAX_BATCH, 1000);
  assert.equal(p({ t: 'lock.req', guids: [] }).ok, false);
  assert.equal(p({ t: 'lock.req', guids: guids(1001) }).ok, false);
  assert.equal(p({ t: 'lock.req', guids: guids(1000) }).ok, true);
  assert.equal(p({ t: 'lock.release', guids: [G] }).ok, true);
  assert.equal(p({ t: 'lock.release', guids: ['no-uuid'] }).ok, false);
});

test('op: transform de 15 o 17 números se rechaza', () => {
  assert.equal(p({ t: 'op', changes: [{ guid: G, transform: ID }] }).ok, true);
  assert.equal(p({ t: 'op', changes: [{ guid: G, transform: ID.slice(1) }] }).ok, false);
  assert.equal(p({ t: 'op', changes: [{ guid: G, transform: [...ID, 0] }] }).ok, false);
});

test('op: 1e999 (Infinity) se rechaza', () => {
  const raw = `{"t":"op","changes":[{"guid":"${G}","transform":[1e999,0,0,0,0,1,0,0,0,0,1,0,0,0,0,1]}]}`;
  assert.equal(parseMessage(raw).ok, false);
});

test('op: texto dentro de transform se rechaza', () => {
  const t = [...ID]; t[3] = '0';
  assert.equal(p({ t: 'op', changes: [{ guid: G, transform: t }] }).ok, false);
});

test('op: changes vacío o no arreglo se rechaza', () => {
  assert.equal(p({ t: 'op', changes: [] }).ok, false);
  assert.equal(p({ t: 'op', changes: {} }).ok, false);
});

test('texto que no es JSON se rechaza', () => {
  const r = parseMessage('{no json');
  assert.equal(r.ok, false);
  assert.equal(typeof r.error, 'string');
});

test('JSON que no es objeto se rechaza', () => {
  assert.equal(parseMessage('null').ok, false);
  assert.equal(parseMessage('[1]').ok, false);
});

test('t desconocido se rechaza', () => {
  assert.equal(p({ t: 'zzz' }).ok, false);
});

test('t heredado de Object.prototype o no texto se rechaza sin lanzar', () => {
  for (const raw of ['{"t":"__proto__"}', '{"t":"__defineGetter__"}', '{"t":"constructor"}', '{"t":{"toString":1}}']) {
    const r = parseMessage(raw);
    assert.equal(r.ok, false, raw);
  }
});

test('campos extra se ignoran', () => {
  const r = p({ t: 'hello', clientId: G, name: 'Ana', extra: 1 });
  assert.equal(r.ok, true);
  assert.equal(r.msg.name, 'Ana');
});

test('acepta Buffer', () => {
  assert.equal(parseMessage(Buffer.from(JSON.stringify({ t: 'lock.req', guids: [G] }))).ok, true);
});
