// Protocole CH57x (0x1189:0x8840) – même logique que PadProtocol.swift. Utilisable dans le navigateur et Node.
(function (root) {
  const MOD = { ctrl: 1, shift: 2, alt: 4, meta: 8 };

  const KNOB = ['ccw', 'press', 'cw'];
  const buttonSlot = (n) => 'b' + n;
  const knobSlot = (n, a) => `k${n}.${KNOB[a]}`;

  function keyID(slot) {
    let m = /^b(\d+)$/.exec(slot);
    if (m) return +m[1] + 1;
    m = /^k(\d+)\.(ccw|press|cw)$/.exec(slot);
    if (m) return 16 + 3 * +m[1] + KNOB.indexOf(m[2]);
    return null;
  }

  function frame(bytes) {
    const b = new Array(64).fill(0);
    bytes.slice(0, 64).forEach((v, i) => { b[i] = v & 0xff; });
    return b;
  }

  function bind(layer, key, a) {
    const msg = [0x03, 0xfe, key, layer + 1, 0, 0, 0, 0, 0, 0];
    if (a.kind === 'keys') {
      if (!a.accords || !a.accords.length) return null;
      msg[4] = 1;
      const list = a.accords.slice(0, 18);
      msg.push(list.length === 1 && list[0].code === 0 ? 0 : list.length);
      list.forEach((x) => msg.push(x.mods, x.code));
    } else if (a.kind === 'media') {
      msg[4] = 2;
      const v = a.media || 0xcd;
      msg.push(0, v & 0xff, v >> 8, 0, 0, 0, 0);
    } else return null;
    return [frame(msg), frame([0x03, 0xaa, 0xaa]), frame([0x03, 0xfd, 0xfe, 0xff]), frame([0x03, 0xaa, 0xaa])];
  }

  function ledCode(l) {
    if (l.mode === 0) return 0;
    if (l.mode === 1) return l.color === 0 ? 5 : (l.color << 4) | 1;
    return (Math.max(1, l.color) << 4) | l.mode;
  }

  function led(layer, l) {
    return [frame([0x03, 0xfe, 0xb0, layer + 1, 0x08, 0, 0, 0, 0, 0, 0x01, 0x00, ledCode(l)]), frame([0x03, 0xfd, 0xfe, 0xff])];
  }

  function messages(p) {
    const out = [];
    const layers = Math.max(1, Math.min(3, p.layers));
    for (let layer = 0; layer < layers; layer++) {
      Object.keys(p.data[layer] || {}).sort().forEach((slot) => {
        const id = keyID(slot);
        const m = id == null ? null : bind(layer, id, p.data[layer][slot]);
        if (m) out.push(...m);
      });
      out.push(...led(layer, p.led[layer]));
    }
    return out;
  }

  // KeyboardEvent.code → usage HID (indépendant de la disposition du clavier).
  const HID = { Enter: 0x28, Escape: 0x29, Backspace: 0x2a, Tab: 0x2b, Space: 0x2c, Minus: 0x2d, Equal: 0x2e,
    BracketLeft: 0x2f, BracketRight: 0x30, Backslash: 0x31, Semicolon: 0x33, Quote: 0x34, Backquote: 0x35,
    Comma: 0x36, Period: 0x37, Slash: 0x38, CapsLock: 0x39, PrintScreen: 0x46, ScrollLock: 0x47, Pause: 0x48,
    Insert: 0x49, Home: 0x4a, PageUp: 0x4b, Delete: 0x4c, End: 0x4d, PageDown: 0x4e, ArrowRight: 0x4f,
    ArrowLeft: 0x50, ArrowDown: 0x51, ArrowUp: 0x52, NumpadDivide: 0x54, NumpadMultiply: 0x55,
    NumpadSubtract: 0x56, NumpadAdd: 0x57, NumpadEnter: 0x58, NumpadDecimal: 0x63, IntlBackslash: 0x64 };
  const LABEL = { Enter: '↩', Escape: 'Échap', Backspace: '⌫', Tab: '⇥', Space: 'Espace', ArrowRight: '→',
    ArrowLeft: '←', ArrowDown: '↓', ArrowUp: '↑', Delete: 'Suppr', PageUp: 'Pg↑', PageDown: 'Pg↓',
    Minus: '-', Equal: '=', BracketLeft: '[', BracketRight: ']', Backslash: '\\', Semicolon: ';',
    Quote: "'", Backquote: '`', Comma: ',', Period: '.', Slash: '/' };
  for (let i = 0; i < 26; i++) { HID['Key' + String.fromCharCode(65 + i)] = 0x04 + i; LABEL['Key' + String.fromCharCode(65 + i)] = String.fromCharCode(65 + i); }
  for (let i = 1; i <= 9; i++) { HID['Digit' + i] = 0x1d + i; LABEL['Digit' + i] = '' + i; HID['Numpad' + i] = 0x58 + i; LABEL['Numpad' + i] = 'Pavé ' + i; }
  HID.Digit0 = 0x27; LABEL.Digit0 = '0'; HID.Numpad0 = 0x62; LABEL.Numpad0 = 'Pavé 0';
  for (let i = 1; i <= 12; i++) { HID['F' + i] = 0x39 + i; LABEL['F' + i] = 'F' + i; }
  for (let i = 13; i <= 24; i++) { HID['F' + i] = 0x68 + i - 13; LABEL['F' + i] = 'F' + i; }

  function accordFromEvent(e) {
    const code = HID[e.code];
    if (code == null) return null;
    const mods = (e.ctrlKey ? 1 : 0) | (e.shiftKey ? 2 : 0) | (e.altKey ? 4 : 0) | (e.metaKey ? 8 : 0);
    return { mods, code, label: LABEL[e.code] || e.code };
  }

  const MEDIA = [
    [0xcd, 'Lecture / Pause'], [0xb5, 'Piste suivante'], [0xb6, 'Piste précédente'], [0xb7, 'Stop'],
    [0xe2, 'Muet'], [0xe9, 'Volume +'], [0xea, 'Volume −'], [0x6f, 'Luminosité +'], [0x70, 'Luminosité −'],
    [0x192, 'Calculatrice'], [0x19e, 'Verrouiller l’écran'], [0x223, 'Page d’accueil web'],
    [0x224, 'Page précédente'], [0x225, 'Page suivante'],
  ];

  const api = { MOD, buttonSlot, knobSlot, keyID, frame, bind, led, ledCode, messages, accordFromEvent, MEDIA, HID };
  if (typeof module !== 'undefined' && module.exports) module.exports = api;
  else root.Pad = api;
})(typeof window !== 'undefined' ? window : globalThis);
