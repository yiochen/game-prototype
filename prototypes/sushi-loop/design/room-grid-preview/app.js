// Canvas UI for the room grid prototype. Rules are in engine.js, tuning in balance.js.
// Design: docs/room-grid-design.md. Each room's own active view is stood in for by buttons in the panel.
import { BALANCE as B } from './balance.js';
import * as E from './engine.js';

const $ = (s) => document.querySelector(s);
const SAVE = 'sushi-loop-room-grid-v2';
const fresh = new URLSearchParams(location.search).has('fresh');
const canvas = $('#board'), ctx = canvas.getContext('2d');
const INK = '#2a2f45', GOLD = '#e0a12f', RED = '#d0443a', TEAL = '#1f8a8a', CORAL = '#c2562a', CASH = '#3f8f4f';
const SEA = 0.75, SPEEDS = [1, 4, 16];

let state = load() || E.createGame(Date.now() % 100000);
let sel = null, warn = null, speed = 0, acc = 0, last = performance.now(), effects = [], earnedLog = [];
let W = 0, H = 0, dpr = 1, G = { s: 40, ox: 0, oy: 0 };

function load() {
  if (fresh) return null;
  try { const s = JSON.parse(localStorage.getItem(SAVE)); return s?.v === 2 ? { ...s, events: [] } : null; } catch { return null; }
}
function save() { if (!fresh) try { localStorage.setItem(SAVE, JSON.stringify({ ...state, events: [] })); } catch { /* storage may be off */ } }

// --- geometry --------------------------------------------------------------------------------------------
function resize() {
  const r = canvas.getBoundingClientRect();
  dpr = Math.min(3, window.devicePixelRatio || 1); W = r.width; H = r.height;
  canvas.width = Math.round(W * dpr); canvas.height = Math.round(H * dpr);
  const ww = E.WORLD.w + 0.1, wh = E.WORLD.h + SEA;
  const s = Math.min(W / ww, H / wh);
  G = { s, ox: (W - s * E.WORLD.w) / 2, oy: (H - s * wh) / 2 };
}
new ResizeObserver(resize).observe(canvas); resize();
const px = (x, y) => [G.ox + x * G.s, G.oy + y * G.s];
const centre = (c, r) => { const b = canvas.getBoundingClientRect(), [a, d] = px(E.plotX(c) + 0.5, E.plotY(r) + 0.5); return [b.left + a, b.top + d]; };
function plotAtPoint(e) {
  const b = canvas.getBoundingClientRect(), x = (e.clientX - b.left - G.ox) / G.s, y = (e.clientY - b.top - G.oy) / G.s;
  for (let c = 0; c < B.cols; c++) for (let r = 0; r < B.rows; r++) {
    const X = E.plotX(c), Y = E.plotY(r);
    if (x >= X - B.gap / 2 && x < X + 1 + B.gap / 2 && y >= Y - B.gap / 2 && y < Y + 1 + B.gap / 2) return [c, r];
  }
  return null;
}

// --- input -----------------------------------------------------------------------------------------------
function say(res) { if (!res.ok && res.why) { warn = { text: res.why, until: performance.now() + 2400 }; } ui(); return res.ok; }
canvas.addEventListener('pointerdown', (e) => {
  const at = plotAtPoint(e);
  sel = at ? E.key(...at) : null;
  // The grid tap on a guest room collects every note on its floor.
  const p = at && E.plot(state, ...at);
  if (p?.kind === 'guest' && p.notes.length) { const res = E.collect(state, ...at); pop(...at, `💵+${res.coins}`, CASH); save(); }
  ui();
});
const act = {
  open: ([c, r]) => { if (say(E.open(state, c, r))) pop(c, r, '🔓'); },
  clear: ([c, r]) => { if (say(E.clear(state, c, r))) pop(c, r, '🧹'); },
  build: ([c, r], kind) => { if (say(E.build(state, c, r, kind))) { pop(c, r, '✨'); banner(`${E.plot(state, c, r).name} is open`); } },
  demolish: ([c, r]) => { const p = E.plot(state, c, r); if (!confirm(`Demolish ${p.name}? You get ${E.refund(p)} back, and its pipes go.`)) return; const res = E.demolish(state, c, r); if (say(res)) pop(c, r, `+${res.coins}`); },
  up: ([c, r]) => { if (say(E.upgrade(state, c, r))) pop(c, r, '⬆️'); },
  plater: ([c, r]) => { if (say(E.plater(state, c, r))) pop(c, r, '🍽️'); },
  recipe: ([c, r], arg) => { const [o, id] = arg.split('|'); say(E.setRecipe(state, c, r, +o, id)); },
  link: ([c, r], arg) => { const [o, to] = arg.split('|'); say(E.link(state, c, r, +o, to || null)); },
  collect: ([c, r]) => { const res = E.collect(state, c, r); if (say(res)) pop(c, r, `💵+${res.coins}`, CASH); },
  rush: ([c, r]) => { if (say(E.rush(state, c, r))) banner('🔥 Rush! Everything in the kitchen runs twice as fast'); },
  trip: ([c, r]) => { const res = E.tapTrip(state); if (say(res)) pop(c, r, `🔩+${res.salvage}`, '#3d5a73'); },
  dive: () => say(E.dive(state)),
};
$('#sel').addEventListener('click', (e) => {
  const b = e.target.closest('button[data-act]');
  if (!b || b.disabled || !sel) return;
  act[b.dataset.act](E.xy(sel), b.dataset.arg);
  save(); ui();
});
$('#cheat').onclick = () => { state.coins += 10000; state.salvage += 200; save(); ui(); };
$('#speed').onclick = () => { speed = (speed + 1) % SPEEDS.length; ui(); };
$('#reset').onclick = () => { if (!confirm('Start the pier over?')) return; state = E.createGame(Date.now() % 100000); sel = null; save(); ui(); };

// --- feedback ----------------------------------------------------------------------------------------------
function banner(text) {
  const b = $('#banner');
  b.innerHTML = `<span>${text}</span>`; b.classList.remove('show'); void b.offsetWidth; b.classList.add('show');
}
function pop(c, r, text, color = INK) {
  if (effects.length > 40) effects.shift();
  effects.push({ x: E.plotX(c) + 0.5 + (Math.random() - 0.5) * 0.4, y: E.plotY(r) + 0.4, text, color, born: performance.now() });
}
let dropPop = {};
function events() {
  for (const ev of state.events) {
    const at = ev.at && E.xy(ev.at);
    if (ev.type === 'eat' && speed < 2) pop(...at, `+${ev.coins}`, ev.dish === 'market' ? '#8a8577' : TEAL);
    else if (ev.type === 'drop' && state.t - (dropPop[ev.at] || -99) > 3) { dropPop[ev.at] = state.t; pop(...at, 'Dropped', RED); }
    else if (ev.type === 'full' && speed < 2) pop(...at, 'Full', RED);
    else if (ev.type === 'reveal') banner('⚓ The dock is clear: dive for new ingredients');
    else if (ev.type === 'catch') {
      const C = B.catches[ev.id], R = Object.values(B.recipes).find((r) => r.catch === ev.id);
      banner(ev.first ? `${C.icon} ${C.name} caught! A new ingredient for every kitchen: ${R.name} · +${ev.coins} · 🔩+${ev.salvage}`
        : `${C.icon} Another ${C.name}: +${ev.coins} · 🔩+${ev.salvage}`);
    } else if (ev.type === 'stars') banner(`★ Reputation ${ev.level}: +${ev.coins}. Guest rooms can grow to level ${Math.min(ev.level + 1, B.guest.seats.length)}`);
    else if (ev.type === 'mastery') {
      const R = Object.values(B.recipes).find((r) => r.mastery === ev.level && !r.catch);
      banner(`🔪 Mastery ${ev.level}: +${ev.coins}.${R ? ` ${R.name} unlocked.` : ''} Kitchens and Platers can grow`);
    }
  }
  state.events.length = 0;
}

// --- panel -------------------------------------------------------------------------------------------------
const fmt = (n) => Math.round(n).toLocaleString('en-US');
const btn = (actName, label, { arg, cost, buy, off, pressed, why, unit } = {}) =>
  `<button data-act="${actName}"${arg != null ? ` data-arg="${arg}"` : ''}${buy ? ' class="buy"' : ''}${off ? ' disabled' : ''}${pressed != null ? ` aria-pressed="${pressed}"` : ''}${why ? ` title="${why}"` : ''}>${label}${cost ? `<s>${unit || ''}${fmt(cost)}</s>` : ''}</button>`;
const dish = (id) => (id === 'market' ? `${B.market.icon} ${B.market.name}` : `${B.recipes[id].icon} ${B.recipes[id].name}`);
const shapeText = (c, r) => { const sh = E.shape(c, r); return `<b>${sh.in}</b> inlet${sh.in === 1 ? '' : 's'} · <b>${sh.out}</b> outlet${sh.out === 1 ? '' : 's'}`; };
const suits = (c, r) => { const sh = E.shape(c, r); return sh.in >= 3 ? 'Plenty of inlets: a kitchen here can make three-part dishes.' : sh.in <= 1 ? 'Few inlets: better as a guest room.' : 'Suits either kind of room.'; };
const tier = (t) => `<span class="plate" style="--c:${B.plater.colors[t]}"></span>${B.plater.tiers[t]}`;

function panel() {
  if (!sel) return `<h2>The pier</h2><p>Tap a plot. Every plot shows its inlets and outlets, even before it opens. Any plot can be a guest room or a kitchen. Tap a guest room to collect its tips.</p>`;
  const [c, r] = E.xy(sel), p = E.plot(state, c, r), where = r === E.SHORE ? 'on the shore' : 'inland';
  if (!p) {
    const can = E.canOpen(state, c, r), price = E.openPrice(state);
    const head = `<h2>Closed plot <small>${where}</small></h2><p>${shapeText(c, r)}. ${suits(c, r)}</p>`;
    if (can.why?.startsWith('Open a plot')) return `${head}<p>Open a plot next to the restaurant first.</p>`;
    const need = E.varietyNeeded(state);
    return `${head}${need ? `<p>Needs <b>${need}</b> kind${need > 1 ? 's' : ''} of dish being served (now ${E.varietyNow(state)}).</p>` : ''}<div class="btns">${btn('open', 'Open', { cost: price, buy: true, off: !can.ok, why: can.why })}</div>`;
  }
  if (p.st === 'trash') {
    const piece = p.trash[0];
    return `<h2>${p.becomes === 'dock' ? 'The dock, under trash' : 'Trash-filled plot'} <small>${p.trash.length} piece${p.trash.length > 1 ? 's' : ''} left</small></h2>
      <p>${p.becomes === 'dock' ? 'Clear it to reach the sea and send the submarine out.' : `${shapeText(c, r)}. Clear it to build on it.`}</p>
      <div class="btns">${btn('clear', 'Clear 🗑️', { cost: piece.price, buy: true, off: state.coins < piece.price })}</div>`;
  }
  if (p.st === 'empty') {
    const kinds = Object.entries(B.build).map(([k, K]) => {
      const can = E.canBuild(state, c, r, k);
      return btn('build', `${K.icon} ${K.name}`, { arg: k, cost: K.price, off: !can.ok, why: can.why });
    }).join('');
    return `<h2>Cleared plot <small>${where}</small></h2><p>${shapeText(c, r)}. ${suits(c, r)}</p><div class="btns">${kinds}</div>`;
  }
  const upCost = E.upgradeCost(p), up = E.canUpgrade(state, p);
  const upBtn = (label, unit) => (upCost == null ? '' : btn('up', label, { cost: upCost, off: !up.ok, why: up.why, unit }));
  const gate = !up.ok && up.why && !up.why.startsWith('Costs') && upCost != null ? `<p>${up.why}.</p>` : '';
  const demo = p.kind === 'dock' ? '' : btn('demolish', 'Demolish', { off: false, why: `Refunds ${E.refund(p)}` });
  // Where each outlet sends: nowhere, or a guest room with a free inlet.
  const outRow = (o, i) => {
    const targets = [['', 'None'], ...E.rooms(state, 'guest').filter(([gk]) => gk !== sel).map(([gk, g]) => [gk, g.name.replace('Guest room', 'Guest')])];
    return targets.map(([to, label]) => {
      const can = E.canLink(state, sel, i, to || null), cost = o.to === (to || null) ? 0 : E.linkCost(state, sel, to || null);
      return btn('link', label, { arg: `${i}|${to}`, pressed: (o.to || '') === to, cost, off: !can.ok && o.to !== to, why: can.why });
    }).join('');
  };
  if (p.kind === 'guest') {
    const ins = E.inbound(state, sel), sh = E.shape(c, r), cash = E.notesValue(p);
    const outs = p.outs.map((o, i) => `<div class="btns"><label>Out ${i + 1}</label>${outRow(o, i)}</div>`).join('');
    return `<h2>${p.name} <small>${'★'.repeat(p.level)} · ${E.seats(p)} seats · ${E.arrivals(p)} guests a minute</small></h2>
      <p>Seated <b>${p.seated.length}/${E.seats(p)}</b> · asks for <b>${dish(p.ask)}</b> (×${B.guest.askBonus}) · earned <b>${fmt(p.earned)}</b></p>
      <p>${ins.length ? `Inlets <b>${ins.length}/${sh.in}</b> fed by <b>${ins.map(([fk]) => state.plots[fk].name).join(', ')}</b> · ${p.held.length}/${B.guest.hold} plates on its belt` : `No pipe in: guests eat market plates at <b>+${B.market.value - B.market.cost}</b>. ${sh.in} free inlet${sh.in === 1 ? '' : 's'}.`}</p>
      ${E.dropping(state, p) ? `<p class="bad">Dropping plates (${fmt(p.dropped)} so far): add seats, or pipe an outlet on to another guest room.</p>` : ''}
      ${outs}
      ${gate}<div class="btns">${btn('collect', `💵 Collect tips · ${p.notes.length}/${B.tips.cap}`, { cost: cash, off: !p.notes.length })}${upBtn('Upgrade ★')}${demo}</div>`;
  }
  if (p.kind === 'kitchen') {
    const lines = p.outs.map((o, i) => {
      const recipes = Object.entries(B.recipes).map(([id, R]) => {
        const can = E.recipeOpen(state, id, p);
        return btn('recipe', can.ok ? R.icon : '🔒', { arg: `${i}|${id}`, pressed: o.recipe === id, off: !can.ok, why: can.ok ? `${R.name}, ${R.value}` : can.why });
      }).join('');
      return `<div class="btns"><label>Out ${i + 1}</label>${recipes}</div><div class="btns"><label>to</label>${outRow(o, i)}</div>`;
    }).join('');
    const pc = E.platerCost(p), pl = E.canPlater(state, p);
    const energy = Math.round((p.energy / B.rush.energy) * 100);
    return `<h2>${p.name} <small>${shapeText(c, r).replace(/<\/?b>/g, '')} · ${E.perMin(p)} dishes a minute${p.rush > 0 ? ' 🔥' : ''}</small></h2>
      ${lines}
      <p>Plater: ${tier(p.plater)} plates (×${B.plater.mult[p.plater]}). Sent ${fmt(p.made)}.${p.outs.every((o) => !o.to) ? ' <b class="bad">Nowhere to send: the line stands idle.</b>' : ''}</p>
      <p class="rush"><span>Rush</span><i><span style="width:${p.rush > 0 ? (p.rush / B.rush.ticks) * 100 : energy}%"></span></i>${p.rush > 0 ? 'rushing' : E.rushReady(p) ? '<b>Rush ready</b>: start it inside the kitchen' : `${p.energy}/${B.rush.energy}`}</p>
      ${gate}<div class="btns">${btn('rush', '🔥 In the kitchen: Rush', { off: !E.rushReady(p), why: 'Stands in for the kitchen’s own view' })}${pc != null ? btn('plater', `Plater → ${B.plater.tiers[p.plater + 1]}`, { cost: pc, off: !pl.ok, why: pl.why }) : ''}${upBtn('Faster ⬆️')}${demo}</div>`;
  }
  // dock
  const caught = Object.entries(state.caught).map(([id, n]) => `${B.catches[id].icon}×${n}`).join(' ') || 'nothing yet';
  const ch = E.charged(state), pct = Math.round((state.charge / B.dock.recharge) * 100);
  return `<h2>${p.name} <small>submarine level ${state.sub}</small></h2>
    <p class="rush"><span>Charge</span><i><span style="width:${pct}%"></span></i>${ch ? '<b>Ready</b>' : `${pct}%`}</p>
    <p>Caught: <b>${caught}</b>. A dive pays coins and salvage, and each new creature is a new ingredient. A quick trip from here pays a little salvage, nothing else. Both use the charge.</p>
    <div class="btns">${btn('dive', '🤿 Dive', { buy: true, off: !ch, why: 'Stands in for the dive' })}${btn('trip', `🚢 Quick trip · 🔩${B.dock.tap[state.sub - 1]}`, { off: !ch })}${upBtn('Workshop', '🔩')}</div>`;
}

let lastPanel = '';
function ui() {
  $('#coins').textContent = fmt(state.coins);
  $('#salvage').textContent = fmt(state.salvage);
  const rate = earnedLog.length > 1 ? (earnedLog[earnedLog.length - 1] - earnedLog[0]) * 60 / (earnedLog.length - 1) : 0;
  $('#rate').textContent = rate ? `+${fmt(rate)}/min` : '';
  $('#speed').textContent = `×${SPEEDS[speed]}`; $('#speed').setAttribute('aria-pressed', String(speed > 0));
  for (const track of ['stars', 'mastery']) {
    const pr = E.progress(state, track), el = $(`#${track}`);
    el.querySelector('b').textContent = `${track === 'stars' ? '★' : '🔪'} ${pr.lv}${pr.next ? ` · ${fmt(pr.n)}/${fmt(pr.next)}` : ' · max'}`;
    el.querySelector('i span').style.width = `${Math.min(1, pr.f) * 100}%`;
  }
  const vn = E.varietyNow(state), need = E.varietyNeeded(state), v = $('#variety');
  v.querySelector('b').textContent = `🍱 ${vn}/${need}`;
  v.querySelector('i span').style.width = `${need ? Math.min(1, vn / need) * 100 : 100}%`;
  v.classList.toggle('short', vn < need);
  const flow = $('#flow'), w = warn && performance.now() < warn.until;
  flow.textContent = w ? warn.text : E.hint(state).text; flow.classList.toggle('warn', !!w);
  const html = panel();
  if (html !== lastPanel) { $('#sel').innerHTML = html; lastPanel = html; }
}

// --- drawing -----------------------------------------------------------------------------------------------
function rr(x, y, w, h, rad) { ctx.beginPath(); ctx.roundRect(x, y, w, h, rad); }
function text(t, x, y, size, color = INK, align = 'center', weight = 700) {
  ctx.font = `${weight} ${size}px system-ui, sans-serif`; ctx.fillStyle = color; ctx.textAlign = align; ctx.textBaseline = 'middle'; ctx.fillText(t, x, y);
}
function draw(now) {
  const s = G.s;
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0); ctx.clearRect(0, 0, W, H);
  const [x0, y0] = px(0, 0);
  ctx.fillStyle = '#d4b27c'; rr(x0, y0, E.WORLD.w * s, E.WORLD.h * s, s * 0.08); ctx.fill();
  ctx.strokeStyle = 'rgba(120,80,30,.16)'; ctx.lineWidth = 1;
  for (let y = 0.1; y < E.WORLD.h; y += 0.1) { ctx.beginPath(); ctx.moveTo(x0, y0 + y * s); ctx.lineTo(x0 + E.WORLD.w * s, y0 + y * s); ctx.stroke(); }
  const [sx, sy] = px(-0.2, E.WORLD.h);
  ctx.fillStyle = '#5aa3c8'; ctx.fillRect(sx, sy, (E.WORLD.w + 0.4) * s, SEA * s);
  ctx.strokeStyle = 'rgba(255,255,255,.45)'; ctx.lineWidth = 1.5;
  for (let i = 0; i < 9; i++) {
    const wx = sx + ((i * 0.83 + now / 4000) % (E.WORLD.w + 0.4)) * s, wy = sy + (0.2 + (i % 3) * 0.18) * s;
    ctx.beginPath(); ctx.arc(wx, wy, s * 0.08, Math.PI * 1.1, Math.PI * 1.9); ctx.stroke();
  }
  const [gx, gy] = px(...E.GATE);
  text('🚶 Gate', gx + s * 0.05, gy, Math.max(11, s * 0.13), '#6b4a1c', 'left', 800);

  const hintAt = E.hint(state).at;
  for (let c = 0; c < B.cols; c++) for (let r = 0; r < B.rows; r++) drawPlot(c, r, now, hintAt);
  drawPipes(now);
  for (const w of state.walkers) {
    const [x, y] = px(...E.along(E.guestPath(...E.xy(w.to)), w.d));
    ctx.fillStyle = `hsl(${w.hue} 55% 55%)`;
    ctx.beginPath(); ctx.arc(x, y, s * 0.06, 0, 7); ctx.fill();
  }
  if (sel) {
    const [c, r] = E.xy(sel), [x, y] = px(E.plotX(c) - 0.05, E.plotY(r) - 0.05);
    ctx.strokeStyle = INK; ctx.lineWidth = 3; rr(x, y, s * 1.1, s * 1.1, s * 0.12); ctx.stroke();
  }
  effects = effects.filter((f) => now - f.born < 1100);
  for (const f of effects) {
    const t = (now - f.born) / 1100, [x, y] = px(f.x, f.y - t * 0.35);
    ctx.globalAlpha = 1 - t; text(f.text, x, y, Math.max(10, s * 0.15), f.color, 'center', 800); ctx.globalAlpha = 1;
  }
}

// Inlets as teal ticks on the top wall, outlets as coral ticks on the bottom wall.
function connectors(c, r, x, y, s, faint) {
  const sh = E.shape(c, r);
  ctx.globalAlpha = faint ? 0.75 : 1;
  for (const [n, yy, col] of [[sh.in, y + s * 0.02, TEAL], [sh.out, y + s * 0.98, CORAL]]) {
    for (let i = 0; i < n; i++) {
      const xx = x + s * ((i + 1) / (n + 1));
      ctx.fillStyle = col; rr(xx - s * 0.05, yy - s * 0.035, s * 0.1, s * 0.07, s * 0.02); ctx.fill();
    }
  }
  ctx.globalAlpha = 1;
}
function drawPlot(c, r, now, hintAt) {
  const s = G.s, p = E.plot(state, c, r), [x, y] = px(E.plotX(c), E.plotY(r)), k = E.key(c, r);
  const fs = Math.max(9, s * 0.13);
  if (!p) {
    const can = E.canOpen(state, c, r), adjacent = !can.why?.startsWith('Open a plot'), sh = E.shape(c, r);
    ctx.fillStyle = adjacent ? 'rgba(248,244,235,.55)' : 'rgba(120,100,70,.18)'; rr(x, y, s, s, s * 0.08); ctx.fill();
    if (adjacent) {
      ctx.setLineDash([s * 0.06, s * 0.05]); ctx.strokeStyle = '#8a7350'; ctx.lineWidth = 1.5; rr(x + 2, y + 2, s - 4, s - 4, s * 0.08); ctx.stroke(); ctx.setLineDash([]);
      text(fmt(E.openPrice(state)), x + s / 2, y + s * 0.66, fs, can.ok ? '#9a6a0c' : '#a89c86');
    }
    text(`${sh.in}↓ ${sh.out}↑`, x + s / 2, y + s * 0.42, fs, '#6b4a1c', 'center', 800);
    connectors(c, r, x, y, s, true);
    return;
  }
  if (p.st === 'trash') {
    ctx.fillStyle = '#b5a582'; rr(x, y, s, s, s * 0.08); ctx.fill();
    const icons = ['🗑️', '📦', '🪣', '🧺', '🛢️'];
    p.trash.forEach((t, i) => text(icons[t.id % icons.length], x + s * (0.25 + (i % 3) * 0.25), y + s * (0.3 + Math.floor(i / 3) * 0.32), s * 0.2));
    text(`🧹 ${fmt(p.trash[0].price)}`, x + s / 2, y + s * 0.88, fs, '#4a3a1c');
    if (!p.becomes) connectors(c, r, x, y, s, true);
  } else if (p.st === 'empty') {
    ctx.fillStyle = '#efe4cc'; rr(x, y, s, s, s * 0.08); ctx.fill();
    text('Build', x + s / 2, y + s * 0.45, fs, '#6b4a1c'); text('?', x + s / 2, y + s * 0.62, fs * 1.2, '#9a6a0c');
    connectors(c, r, x, y, s, true);
  } else if (p.kind === 'guest') { drawGuest(p, x, y, s, now, k); connectors(c, r, x, y, s); }
  else if (p.kind === 'kitchen') { drawKitchen(p, x, y, s, now); connectors(c, r, x, y, s); }
  else drawDock(p, x, y, s, now);
  if (hintAt === k && Math.sin(now / 250) > 0) { ctx.strokeStyle = '#4a9b5f'; ctx.lineWidth = 2.5; rr(x - 3, y - 3, s + 6, s + 6, s * 0.1); ctx.stroke(); }
}

function wall(x, y, s, color, door) {
  ctx.strokeStyle = color; ctx.lineWidth = Math.max(2, s * 0.045);
  rr(x, y, s, s, s * 0.08); ctx.stroke();
  if (door) { ctx.fillStyle = '#d4b27c'; ctx.fillRect(x + s * 0.4, y + s - ctx.lineWidth, s * 0.2, ctx.lineWidth * 2); }
}
function plate(d, x, y, size) {
  ctx.fillStyle = B.plater.colors[d.tier]; ctx.strokeStyle = 'rgba(0,0,0,.25)'; ctx.lineWidth = 1;
  ctx.beginPath(); ctx.arc(x, y, size * 0.62, 0, 7); ctx.fill(); ctx.stroke();
  text(B.recipes[d.dish].icon, x, y, size);
}
function drawGuest(p, x, y, s, now, k) {
  const drop = E.dropping(state, p);
  ctx.fillStyle = drop && Math.sin(now / 160) > 0 ? '#f6d2c6' : '#f3e3c3'; rr(x, y, s, s, s * 0.08); ctx.fill();
  const bx = x + s * 0.24, by = y + s * 0.3, bw = s * 0.52, bh = s * 0.34;
  ctx.strokeStyle = '#6f6a60'; ctx.lineWidth = s * 0.07; rr(bx, by, bw, bh, s * 0.1); ctx.stroke();
  const per = 2 * (bw + bh);
  p.held.forEach((d, i) => {
    const t = ((i / Math.max(1, p.held.length)) * per + now / 30) % per;
    let px2, py2;
    if (t < bw) { px2 = bx + t; py2 = by; } else if (t < bw + bh) { px2 = bx + bw; py2 = by + t - bw; }
    else if (t < 2 * bw + bh) { px2 = bx + bw - (t - bw - bh); py2 = by + bh; } else { px2 = bx; py2 = by + bh - (t - 2 * bw - bh); }
    plate(d, px2, py2, s * 0.1);
  });
  const seatsN = E.seats(p);
  for (let i = 0; i < seatsN; i++) {
    const a = (i / seatsN) * Math.PI * 2 - Math.PI / 2, sx = x + s * 0.5 + Math.cos(a) * s * 0.38, sy = y + s * 0.47 + Math.sin(a) * s * 0.29;
    const g = p.seated[i];
    ctx.fillStyle = g ? `hsl(${g.hue} 55% 55%)` : 'rgba(110,90,60,.22)';
    ctx.beginPath(); ctx.arc(sx, sy, s * (g ? 0.05 : 0.035), 0, 7); ctx.fill();
  }
  // tips on the floor
  p.notes.forEach((_, i) => text('💵', x + s * (0.12 + i * 0.09), y + s * 0.8, s * 0.11));
  wall(x, y, s, TEAL, true);
  text(B.recipes[p.ask].icon, x + s * 0.86, y + s * 0.16, s * 0.15);
  text(p.name.replace('Guest room', 'Guest'), x + s * 0.06, y + s * 0.15, Math.max(8, s * 0.1), TEAL, 'left', 800);
  text('★'.repeat(p.level), x + s * 0.94, y + s * 0.86, Math.max(8, s * 0.1), GOLD, 'right');
  if (!E.inbound(state, k).length) text('🍙', x + s * 0.5, y + s * 0.47, s * 0.13);
  if (drop) text('⚠️', x + s * 0.5, y + s * 0.47, s * 0.2);
}
function drawKitchen(p, x, y, s, now) {
  ctx.fillStyle = p.rush > 0 ? '#f7dcc8' : '#e6e3dc'; rr(x, y, s, s, s * 0.08); ctx.fill();
  ctx.strokeStyle = 'rgba(0,0,0,.06)'; ctx.lineWidth = 1;
  for (let i = 1; i < 7; i++) { ctx.beginPath(); ctx.moveTo(x + (i * s) / 7, y); ctx.lineTo(x + (i * s) / 7, y + s); ctx.moveTo(x, y + (i * s) / 7); ctx.lineTo(x + s, y + (i * s) / 7); ctx.stroke(); }
  const pace = p.rush > 0 ? 1300 : 2600;
  p.outs.forEach((o, l) => {
    const ly = y + s * (0.32 + l * (0.36 / Math.max(1, p.outs.length)));
    ctx.strokeStyle = '#6f6a60'; ctx.lineWidth = s * 0.06; ctx.beginPath(); ctx.moveTo(x + s * 0.12, ly); ctx.lineTo(x + s * 0.88, ly); ctx.stroke();
    if (o.to) for (let d = 0; d < 2; d++) plate({ dish: o.recipe, tier: p.plater }, x + s * (0.15 + ((now / pace + d * 0.5 + l * 0.2) % 1) * 0.7), ly, s * 0.09);
  });
  // the rush bar
  const f = p.rush > 0 ? p.rush / B.rush.ticks : p.energy / B.rush.energy;
  ctx.fillStyle = 'rgba(0,0,0,.12)'; rr(x + s * 0.12, y + s * 0.78, s * 0.76, s * 0.06, s * 0.03); ctx.fill();
  ctx.fillStyle = p.rush > 0 ? RED : E.rushReady(p) && Math.sin(now / 200) > 0 ? GOLD : CORAL;
  rr(x + s * 0.12, y + s * 0.78, s * 0.76 * f, s * 0.06, s * 0.03); ctx.fill();
  wall(x, y, s, CORAL, false);
  text(p.name, x + s * 0.06, y + s * 0.15, Math.max(8, s * 0.1), CORAL, 'left', 800);
  if (E.rushReady(p)) text('🔥', x + s * 0.88, y + s * 0.15, s * 0.14);
}
function drawDock(p, x, y, s, now) {
  ctx.fillStyle = '#c99a5c'; rr(x, y, s, s * 0.45, s * 0.08); ctx.fill();
  ctx.fillStyle = '#4b93ba'; rr(x, y + s * 0.4, s, s * 0.6, s * 0.08); ctx.fill();
  const f = state.charge / B.dock.recharge;
  text('🚢', x + s * 0.5, y + s * 0.68 + Math.sin(now / 500) * s * 0.02, s * 0.3);
  ctx.strokeStyle = f >= 1 ? '#7be07b' : '#fff'; ctx.lineWidth = s * 0.04; ctx.beginPath();
  ctx.arc(x + s * 0.5, y + s * 0.68, s * 0.22, -Math.PI / 2, -Math.PI / 2 + f * Math.PI * 2); ctx.stroke();
  wall(x, y, s, '#3d5a73', false);
  text(p.name, x + s * 0.06, y + s * 0.15, Math.max(8, s * 0.1), '#3d5a73', 'left', 800);
  text('🔧', x + s * 0.86, y + s * 0.17, s * 0.14);
}
function drawPipes(now) {
  const s = G.s;
  ctx.lineWidth = Math.max(2, s * 0.04); ctx.lineCap = 'round'; ctx.lineJoin = 'round';
  for (const [fk, p] of E.rooms(state)) {
    (p.outs || []).forEach((o, i) => {
      if (!o.to) return;
      const path = E.pipePath(fk, o.to, i).map(([a, b]) => px(a + 0.06, b + 0.06));
      const col = p.kind === 'kitchen' ? CORAL : TEAL;
      ctx.strokeStyle = p.kind === 'kitchen' ? 'rgba(194,86,42,.35)' : 'rgba(31,138,138,.35)'; ctx.setLineDash([]);
      ctx.beginPath(); path.forEach(([a, b], j) => (j ? ctx.lineTo(a, b) : ctx.moveTo(a, b))); ctx.stroke();
      ctx.strokeStyle = col; ctx.setLineDash([s * 0.05, s * 0.12]); ctx.lineDashOffset = -now / (p.rush > 0 ? 20 : 40);
      ctx.beginPath(); path.forEach(([a, b], j) => (j ? ctx.lineTo(a, b) : ctx.moveTo(a, b))); ctx.stroke();
      ctx.setLineDash([]);
    });
  }
}

// --- loop -------------------------------------------------------------------------------------------------
function frame(now) {
  const dt = Math.min(500, now - last); last = now;
  acc += dt * SPEEDS[speed];
  let ticked = false;
  while (acc >= B.tickMs) {
    acc -= B.tickMs; E.tick(state); ticked = true;
    earnedLog.push(state.stats.earned); if (earnedLog.length > 61) earnedLog.shift();
    events();
  }
  if (ticked) { ui(); if (state.t % 20 === 0) save(); }
  else if (warn && now > warn.until) { warn = null; ui(); }
  draw(now);
  requestAnimationFrame(frame);
}
window.roomGrid = { get state() { return state; }, E, B, centre, run(n) { for (let i = 0; i < n; i++) { E.tick(state); events(); } ui(); }, get sel() { return sel; } };
ui();
requestAnimationFrame(frame);
