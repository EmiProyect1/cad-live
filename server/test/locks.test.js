import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createLocks } from '../src/locks.js';

test('primero que pide, obtiene; el segundo ve al dueño real', () => {
  const l = createLocks();
  assert.deepEqual(l.request('A', ['g1']), [{ guid: 'g1', owner: 'A' }]);
  assert.deepEqual(l.request('B', ['g1', 'g2']), [
    { guid: 'g1', owner: 'A' },
    { guid: 'g2', owner: 'B' },
  ]);
});

test('solo el dueño puede liberar', () => {
  const l = createLocks();
  l.request('A', ['g1']);
  assert.deepEqual(l.release('B', ['g1']), []);
  assert.equal(l.ownerOf('g1'), 'A');
  assert.deepEqual(l.release('A', ['g1']), ['g1']);
  assert.equal(l.ownerOf('g1'), null);
});

test('releaseAll libera solo lo del usuario', () => {
  const l = createLocks();
  l.request('A', ['g1']);
  l.request('B', ['g2', 'g3']);
  assert.deepEqual(l.releaseAll('B'), ['g2', 'g3']);
  assert.deepEqual(l.all(), [{ guid: 'g1', owner: 'A' }]);
});

test('pedir de nuevo algo propio no cambia nada', () => {
  const l = createLocks();
  l.request('A', ['g1']);
  assert.deepEqual(l.request('A', ['g1']), [{ guid: 'g1', owner: 'A' }]);
});
