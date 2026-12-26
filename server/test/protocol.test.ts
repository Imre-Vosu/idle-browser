import assert from 'node:assert/strict';
import { test } from 'node:test';
import { config } from '../src/config.ts';
import { cleanName, parseMessage } from '../src/protocol.ts';

test('rejects malformed messages', () => {
  const bad = [
    '', 'null', '[]', '5', '{', '{"t":"nope"}', '{"t":"move"}', '{"t":"move","s":0,"a":1}',
    '{"t":"move","s":1,"a":256}', '{"t":"move","s":1,"a":-1}', '{"t":"move","s":1.5,"a":1}',
    '{"t":"move","s":"1","a":1}', '{"t":"look","helmet":"__proto__"}', '{"t":"join","v":1,"name":5,"helmet":"none"}',
    '{"t":"join","v":1,"name":"a","helmet":"none","token":5}', '{"t":"ping"}',
  ];
  for (const text of bad) assert.equal(parseMessage(text), null, text);
});

test('accepts whole numbers written as floats, as Godot may send them', () => {
  assert.deepEqual(parseMessage('{"t":"move","s":3.0,"a":64.0}'), { t: 'move', s: 3, a: 64 });
});

test('cleans names', () => {
  assert.equal(cleanName('  Õie   Mänd '), 'Õie Mänd');
  assert.equal(cleanName('<b>Bob</b>\n'), 'bBobb');
  assert.equal([...cleanName('x'.repeat(500))].length, config.name_max_length);
  assert.equal(cleanName(' \u200b!! '), '');
});
