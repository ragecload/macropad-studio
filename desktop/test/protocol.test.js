const assert = require('assert');
const P = require('../src/protocol.js');

// Ctrl+A sur la touche 1 : trame de référence (identique à la version Swift).
const m = P.bind(0, P.keyID('b0'), { kind: 'keys', accords: [{ mods: 1, code: 0x04, label: 'A' }] });
assert.deepStrictEqual(m[0].slice(0, 14), [0x03, 0xfe, 0x01, 0x01, 0x01, 0, 0, 0, 0, 0, 1, 1, 0x04, 0]);
assert.strictEqual(m[0].length, 64);
assert.deepStrictEqual(m[1].slice(0, 3), [3, 0xaa, 0xaa]);
assert.deepStrictEqual(m[2].slice(0, 4), [3, 0xfd, 0xfe, 0xff]);

assert.strictEqual(P.keyID('b11'), 12);
assert.strictEqual(P.keyID('k0.ccw'), 16);
assert.strictEqual(P.keyID('k0.press'), 17);
assert.strictEqual(P.keyID('k1.cw'), 21);

const media = P.bind(0, 17, { kind: 'media', media: 0xe2 });
assert.deepStrictEqual(media[0].slice(0, 14), [3, 0xfe, 17, 1, 2, 0, 0, 0, 0, 0, 0, 0xe2, 0, 0]);

assert.strictEqual(P.ledCode({ mode: 1, color: 0 }), 5);
assert.strictEqual(P.ledCode({ mode: 2, color: 3 }), 0x32);
assert.strictEqual(P.bind(0, 1, { kind: 'none' }), null);

const all = P.messages({ layers: 1, data: [{ b0: { kind: 'keys', accords: [{ mods: 8, code: 6, label: 'C' }] } }], led: [{ mode: 1, color: 0 }] });
assert.strictEqual(all.length, 6);
console.log('protocole OK');
