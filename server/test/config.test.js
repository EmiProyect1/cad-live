import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readConfig } from '../src/config.js';

test('valores por defecto', () => {
  assert.deepEqual(readConfig({}), { port: 8443, graceMs: 60000, tlsCert: undefined, tlsKey: undefined });
  assert.equal(readConfig({ PORT: '', LOCK_GRACE_MS: '', TLS_CERT: '', TLS_KEY: '' }).graceMs, 60000);
});

test('lee números válidos', () => {
  const c = readConfig({ PORT: '9000', LOCK_GRACE_MS: '5000' });
  assert.equal(c.port, 9000);
  assert.equal(c.graceMs, 5000);
});

test('rechaza LOCK_GRACE_MS no numérico o negativo', () => {
  assert.throws(() => readConfig({ LOCK_GRACE_MS: '60s' }), /LOCK_GRACE_MS/);
  assert.throws(() => readConfig({ LOCK_GRACE_MS: '-1' }), /LOCK_GRACE_MS/);
});

test('rechaza PORT fuera de rango', () => {
  assert.throws(() => readConfig({ PORT: 'abc' }), /PORT/);
  assert.throws(() => readConfig({ PORT: '70000' }), /PORT/);
});

test('TLS a medias es un error', () => {
  assert.throws(() => readConfig({ TLS_CERT: 'a.crt' }), /TLS/);
});
