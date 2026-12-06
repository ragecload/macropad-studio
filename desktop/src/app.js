'use strict';
const VID = 0x1189, PID = 0x8840;
const MAC = /Mac/i.test(navigator.platform), WIN = /Win/i.test(navigator.platform);
const META = MAC ? '⌘' : WIN ? 'Win' : 'Super';
const COLORS = ['Blanc', 'Rouge', 'Orange', 'Jaune', 'Vert', 'Cyan', 'Bleu', 'Violet'];
const LEDMODES = ['Éteint', 'Fixe', 'Choc', 'Choc 2', 'Appui'];
const ORIENT = ['Grille normale', 'Grille tournée de 90°', 'Grille tournée de 180°', 'Grille tournée de 270°'];
const KNOBS = ['Rotation ⟲ (−)', 'Appui', 'Rotation ⟳ (+)'];
const $ = (id) => document.getElementById(id);

// ---------- Profil (sauvegardé automatiquement) ----------
function fresh() {
  return { buttons: 12, columns: 4, knobs: 2, layers: 1, orientation: 0, fullFrame: false,
    data: [{}, {}, {}], led: [0, 1, 2].map(() => ({ mode: 1, color: 0 })) };
}
function load() {
  try {
    const p = Object.assign(fresh(), JSON.parse(localStorage.getItem('profile') || '{}'));
    return normalize(p);
  } catch { return fresh(); }
}
// Tolère aussi les profils exportés par la version macOS (types souris/app ignorés).
function normalize(p) {
  p.data = [0, 1, 2].map((i) => {
    const out = {};
    for (const [slot, a] of Object.entries((p.data || [])[i] || {})) {
      if (a && (a.kind === 'keys' || a.kind === 'media')) out[slot] = { kind: a.kind, accords: (a.accords || []).map(({ mods, code, label }) => ({ mods, code, label })), media: a.media || 0xcd };
    }
    return out;
  });
  p.led = [0, 1, 2].map((i) => Object.assign({ mode: 1, color: 0 }, (p.led || [])[i]));
  return p;
}
let profile = load(), layer = 0, selected = 'b0', recording = false;
let saveTimer = null;
function changed() {
  localStorage.setItem('profile', JSON.stringify(profile));
  clearTimeout(saveTimer);
  saveTimer = setTimeout(send, 1000);   // envoi automatique au pad, sans bouton
  render();
}
const act = (slot) => profile.data[layer][slot] || { kind: 'none', accords: [], media: 0xcd };
const setAct = (slot, a) => { profile.data[layer][slot] = a; changed(); };

// ---------- Affichage ----------
function accordText(a) {
  const m = [];
  if (a.mods & 1) m.push(MAC ? '⌃' : 'Ctrl');
  if (a.mods & 4) m.push(MAC ? '⌥' : 'Alt');
  if (a.mods & 2) m.push(MAC ? '⇧' : 'Maj');
  if (a.mods & 8) m.push(META);
  return (MAC ? m.join('') : m.concat(a.label).join('+')) + (MAC ? a.label : '');
}
function summary(a) {
  if (a.kind === 'keys') return a.accords.length ? a.accords.map(accordText).join(' ') : '—';
  if (a.kind === 'media') return (Pad.MEDIA.find((m) => m[0] === a.media) || [0, '—'])[1];
  return '—';
}
function matrix() {
  const C = Math.max(1, profile.columns), R = Math.ceil(profile.buttons / C), N = profile.buttons;
  const old = Array.from({ length: R }, (_, r) => Array.from({ length: C }, (_, c) => (r * C + c < N ? r * C + c : null)));
  const make = (rows, cols, f) => Array.from({ length: rows }, (_, r) => Array.from({ length: cols }, (_, c) => f(r, c)));
  switch (profile.orientation) {
    case 1: return make(C, R, (r, c) => old[R - 1 - c][r]);
    case 2: return make(R, C, (r, c) => old[R - 1 - r][C - 1 - c]);
    case 3: return make(C, R, (r, c) => old[c][C - 1 - r]);
    default: return old;
  }
}
function cell(slot, title, tall) {
  const d = document.createElement('div');
  d.className = 'cell' + (tall ? '' : ' knob') + (slot === selected ? ' sel' : '');
  d.innerHTML = `<span class="n"></span><span class="s"></span>`;
  d.firstChild.textContent = title; d.lastChild.textContent = summary(act(slot));
  d.onclick = () => { selected = slot; recording = false; render(); };
  return d;
}
function renderPad() {
  const pad = $('pad'); pad.textContent = '';
  for (let k = 0; k < profile.knobs; k++) {
    const g = document.createElement('div'); g.className = 'group';
    g.innerHTML = `<small>Encodeur ${k + 1}</small>`;
    const row = document.createElement('div'); row.className = 'row3';
    KNOBS.forEach((t, a) => row.append(cell(Pad.knobSlot(k, a), t, false)));
    g.append(row); pad.append(g);
  }
  const m = matrix(), grid = document.createElement('div');
  grid.className = 'grid'; grid.style.gridTemplateColumns = `repeat(${m[0].length}, minmax(50px, 110px))`;
  m.flat().forEach((i) => {
    if (i == null) { const e = document.createElement('div'); e.className = 'cell empty'; grid.append(e); }
    else grid.append(cell(Pad.buttonSlot(i), '' + (i + 1), true));
  });
  pad.append(grid);
}
function slotName(s) {
  const k = /^k(\d+)\.(ccw|press|cw)$/.exec(s);
  if (k) return `Encodeur ${+k[1] + 1} – ${KNOBS[['ccw', 'press', 'cw'].indexOf(k[2])]}`;
  return 'Touche ' + (+s.slice(1) + 1);
}
const PRESETS = () => {
  const c = MAC ? 8 : 1, sh = 2, al = 4, E = (n, mods, code, label) => ({ n, mods, code, label });
  const g = [
    ['Édition', [E('Copier', c, 0x06, 'C'), E('Coller', c, 0x19, 'V'), E('Couper', c, 0x1b, 'X'), E('Annuler', c, 0x1d, 'Z'),
      E('Rétablir', c | sh, 0x1d, 'Z'), E('Tout sélectionner', c, 0x04, 'A'), E('Enregistrer', c, 0x16, 'S'), E('Rechercher', c, 0x09, 'F')]],
    ['Navigateur', [E('Nouvel onglet', c, 0x17, 'T'), E('Fermer l’onglet', c, 0x1a, 'W'), E('Rouvrir l’onglet', c | sh, 0x17, 'T'),
      E('Actualiser', c, 0x15, 'R'), E('Barre d’adresse', c, 0x0f, 'L')]],
    ['Système', MAC
      ? [E('Capture d’écran', 8 | sh, 0x20, '3'), E('Capture d’une zone', 8 | sh, 0x21, '4'), E('Spotlight', 8, 0x2c, 'Espace'), E('Changer d’app', 8, 0x2b, '⇥')]
      : WIN ? [E('Capture d’écran', 8 | sh, 0x16, 'S'), E('Changer d’app', al, 0x2b, '⇥'), E('Verrouiller', 8, 0x0f, 'L'), E('Explorateur', 8, 0x08, 'E'), E('Bureau', 8, 0x07, 'D')]
        : [E('Changer d’app', al, 0x2b, '⇥'), E('Verrouiller', 8, 0x0f, 'L'), E('Bureau', 8, 0x07, 'D'), E('Terminal', 1 | al, 0x17, 'T')]],
    ['F13–F24 (pour apps tierces)', Array.from({ length: 12 }, (_, i) => E('F' + (13 + i), 0, 0x68 + i, 'F' + (13 + i)))],
  ];
  return g;
};
function renderEditor() {
  const ed = $('editor'), a = act(selected); ed.textContent = '';
  const h = document.createElement('h3'); h.textContent = slotName(selected); ed.append(h);
  const tabs = document.createElement('div'); tabs.className = 'tabs';
  [['none', 'Aucune'], ['keys', 'Clavier'], ['media', 'Média']].forEach(([k, t]) => {
    const b = document.createElement('button'); b.textContent = t; b.className = a.kind === k ? 'on' : '';
    b.onclick = () => { recording = false; setAct(selected, { ...a, kind: k }); }; tabs.append(b);
  });
  ed.append(tabs);
  if (a.kind === 'keys') {
    const chips = document.createElement('div'); chips.className = 'chips';
    a.accords.forEach((x, i) => {
      const c = document.createElement('span'); c.className = 'chip'; c.textContent = accordText(x) + ' ✕'; c.style.cursor = 'pointer';
      c.onclick = () => setAct(selected, { ...a, accords: a.accords.filter((_, j) => j !== i) }); chips.append(c);
    });
    if (!a.accords.length) chips.textContent = 'Aucun raccourci';
    ed.append(chips);
    const r = document.createElement('button'); r.className = 'rec' + (recording ? ' on' : '');
    r.textContent = recording ? 'Appuyez sur la combinaison… (Échap pour annuler)' : 'Enregistrer un raccourci';
    r.onclick = () => { recording = !recording; renderEditor(); r.blur(); }; ed.append(r);
    PRESETS().forEach(([name, items]) => {
      const t = document.createElement('h4'); t.textContent = name; ed.append(t);
      const box = document.createElement('div'); box.className = 'presets';
      items.forEach((p) => {
        const b = document.createElement('button'); b.textContent = p.n;
        b.onclick = () => setAct(selected, { ...a, accords: [...a.accords, { mods: p.mods, code: p.code, label: p.label }].slice(0, 18) });
        box.append(b);
      });
      ed.append(box);
    });
  } else if (a.kind === 'media') {
    const s = document.createElement('select');
    Pad.MEDIA.forEach(([v, t]) => s.append(new Option(t, v, false, v === a.media)));
    s.onchange = () => setAct(selected, { ...a, media: +s.value }); ed.append(s);
  } else ed.append(Object.assign(document.createElement('p'), { textContent: 'Cette touche ne fait rien. Choisissez « Clavier » ou « Média ».', style: 'color:var(--dim)' }));
}
document.addEventListener('keydown', (e) => {
  if (!recording) return;
  e.preventDefault();
  if (e.code === 'Escape' && !e.ctrlKey && !e.metaKey && !e.altKey) { recording = false; return renderEditor(); }
  const x = Pad.accordFromEvent(e);
  if (!x) return;
  const a = act(selected);
  recording = false;
  setAct(selected, { ...a, kind: 'keys', accords: [...a.accords, x].slice(0, 18) });
}, true);

function render() {
  const sel = $('layer'); sel.hidden = profile.layers < 2; sel.textContent = '';
  for (let i = 0; i < profile.layers; i++) sel.append(new Option('Couche ' + (i + 1), i, false, i === layer));
  renderPad(); renderEditor();
}

// ---------- WebHID : connexion et envoi ----------
let device = null;
const setStatus = (on) => { const s = $('status'); s.className = 'status ' + (on ? 'on' : 'off'); s.textContent = on ? '● Pad connecté' : '● Pad non connecté'; };
const bar = (t) => { $('bar').textContent = t; };

async function connect() {
  if (!navigator.hid) { bar('WebHID indisponible dans cet environnement.'); return false; }
  if (device && device.opened) return true;
  const known = (await navigator.hid.getDevices()).filter((d) => d.vendorId === VID && d.productId === PID);
  let d = known.find((x) => x.collections.some((c) => c.usagePage === 0xff00)) || known[0];
  if (!d) {
    try { [d] = await navigator.hid.requestDevice({ filters: [{ vendorId: VID, productId: PID }] }); } catch { /* aucun pad */ }
  }
  if (!d) { setStatus(false); return false; }
  try { if (!d.opened) await d.open(); } catch (e) { bar('Ouverture impossible : ' + e.message + (/Linux/i.test(navigator.platform) ? ' (voir la règle udev du README)' : '')); setStatus(false); return false; }
  device = d; setStatus(true); return true;
}
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let sending = false, again = false;
async function send() {
  if (sending) { again = true; return; }
  sending = true;
  try {
    if (!(await connect())) { bar('Pad non connecté : les réglages seront envoyés dès sa connexion.'); return; }
    const frames = Pad.messages(profile);
    for (const f of frames) {
      // Le premier octet (0x03) est l'ID de rapport ; WebHID le prend à part.
      await device.sendReport(0x03, new Uint8Array(profile.fullFrame ? [...f.slice(1), 0] : f.slice(1)));
      await sleep(20);
    }
    bar(`Envoyé au pad (${frames.length} trames) – ${new Date().toLocaleTimeString()}`);
  } catch (e) { bar('Envoi impossible : ' + e.message); setStatus(false); device = null; }
  finally { sending = false; if (again) { again = false; send(); } }
}
if (navigator.hid) {
  navigator.hid.addEventListener('connect', (e) => { if (e.device.vendorId === VID) { bar('Pad détecté'); send(); } });
  navigator.hid.addEventListener('disconnect', (e) => { if (e.device === device) { device = null; setStatus(false); bar('Pad déconnecté'); } });
}

// ---------- Barre d'outils et réglages ----------
$('layer').onchange = (e) => { layer = +e.target.value; render(); };
$('rotate').onclick = () => { profile.orientation = (profile.orientation + 1) % 4; changed(); };
$('exportBtn').onclick = () => {
  const a = document.createElement('a');
  a.href = URL.createObjectURL(new Blob([JSON.stringify(profile, null, 2)], { type: 'application/json' }));
  a.download = 'macropad-profil.json'; a.click();
};
$('importBtn').onclick = () => $('file').click();
$('file').onchange = async (e) => {
  const f = e.target.files[0]; if (!f) return;
  try { profile = normalize(Object.assign(fresh(), JSON.parse(await f.text()))); layer = 0; selected = 'b0'; changed(); bar('Profil importé'); }
  catch { bar('Fichier de profil invalide'); }
  e.target.value = '';
};
ORIENT.forEach((t, i) => $('sOrient').append(new Option(t, i)));
LEDMODES.forEach((t, i) => $('sLedMode').append(new Option(t, i)));
function fillColors() {
  const m = +$('sLedMode').value, c = $('sColor') || $('sLedColor'); c.textContent = '';
  COLORS.forEach((t, i) => { if (m === 1 || i > 0) c.append(new Option(t, i)); });
  c.value = Math.max(profile.led[layer].color, m === 1 ? 0 : 1);
}
function openSettings() {
  $('sButtons').value = profile.buttons; $('sColumns').value = profile.columns; $('sKnobs').value = profile.knobs;
  $('sLayers').value = profile.layers; $('sOrient').value = profile.orientation; $('sFull').checked = profile.fullFrame;
  $('sLedMode').value = profile.led[layer].mode; $('ledLayer').textContent = `(couche ${layer + 1})`; fillColors();
  $('settings').showModal();
}
const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, parseInt(v, 10) || lo));
function applySettings() {
  profile.buttons = clamp($('sButtons').value, 1, 15); profile.columns = clamp($('sColumns').value, 1, 6);
  profile.knobs = clamp($('sKnobs').value, 0, 3); profile.layers = clamp($('sLayers').value, 1, 3);
  profile.orientation = +$('sOrient').value; profile.fullFrame = $('sFull').checked;
  profile.led[layer] = { mode: +$('sLedMode').value, color: +$('sLedColor').value };
  if (layer >= profile.layers) layer = 0;
  changed();
}
$('settingsBtn').onclick = openSettings;
$('sLedMode').onchange = () => { fillColors(); };
$('settings').addEventListener('close', applySettings);

render();
setTimeout(send, 400);   // au démarrage : connexion et envoi automatiques
