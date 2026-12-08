'use strict';
/*
 * Classroom panel UI. No dependencies.
 * Motion model: every animated value is a spring that starts from its current value and
 * velocity, so any transition can be grabbed or reversed mid-flight. Gestures track the
 * pointer 1:1 and hand their release velocity to the spring.
 */

// ------------------------------------------------------------------ motion core

const reduceMQ = matchMedia('(prefers-reduced-motion: reduce)');
let reduced = reduceMQ.matches;
reduceMQ.addEventListener('change', e => { reduced = e.matches; });

const running = new Set();
let rafId = 0;
let lastT = 0;
function frame(t) {
  const dt = Math.min(Math.max((t - lastT) / 1000, 0), 1 / 30);
  lastT = t;
  for (const s of Array.from(running)) s.step(dt);
  rafId = running.size ? requestAnimationFrame(frame) : 0;
}
function wakeLoop(s) {
  running.add(s);
  if (!rafId) { lastT = performance.now(); rafId = requestAnimationFrame(frame); }
}

// Spring defaults (response in seconds, damping ratio):
const MOVE = { response: 0.4, damping: 1 };      // reposition, no bounce
const SHEET = { response: 0.3, damping: 0.8 };   // drawer after a flick
const PRESS = { response: 0.15, damping: 1 };
const RELEASE = { response: 0.35, damping: 0.75 };

class Spring {
  constructor(value, onUpdate, precision = 0.01) {
    this.value = value; this.target = value; this.velocity = 0;
    this.onUpdate = onUpdate; this.precision = precision;
    this.configure(MOVE);
  }
  configure({ response, damping }) {
    this.k = Math.pow((2 * Math.PI) / response, 2);
    this.c = (4 * Math.PI * damping) / response;
    return this;
  }
  to(target, opts = {}) {
    this.configure({ response: opts.response || MOVE.response, damping: opts.damping == null ? MOVE.damping : opts.damping });
    if (opts.velocity != null) this.velocity = opts.velocity;
    this.target = target;
    if (reduced || document.hidden) return this.jump(target); // reduced motion: instant; background tab: no rAF
    wakeLoop(this);
    return this;
  }
  jump(v) { // direct manipulation: no physics, follow the finger
    this.value = v; this.target = v; this.velocity = 0;
    running.delete(this);
    this.onUpdate(v);
    return this;
  }
  step(dt) {
    const n = Math.max(1, Math.ceil(dt * 240));
    const h = dt / n;
    for (let i = 0; i < n; i++) {
      const a = -this.k * (this.value - this.target) - this.c * this.velocity;
      this.velocity += a * h;
      this.value += this.velocity * h;
    }
    if (Math.abs(this.value - this.target) < this.precision && Math.abs(this.velocity) < this.precision * 10) {
      this.value = this.target; this.velocity = 0; running.delete(this);
    }
    this.onUpdate(this.value);
  }
}

class VelocityTracker {
  constructor() { this.samples = []; }
  reset() { this.samples = []; }
  add(x) {
    const t = performance.now();
    this.samples.push([x, t]);
    while (this.samples.length > 2 && t - this.samples[0][1] > 100) this.samples.shift();
  }
  get() { // units per second
    if (this.samples.length < 2) return 0;
    const [x0, t0] = this.samples[0];
    const [x1, t1] = this.samples[this.samples.length - 1];
    return t1 > t0 ? ((x1 - x0) / (t1 - t0)) * 1000 : 0;
  }
}

// Where momentum would carry a flick (exponential decay, UIScrollView "normal" rate).
const project = (velocity, rate = 0.998) => (velocity / 1000) * rate / (1 - rate);
const rubber = (overshoot, dimension, c = 0.55) =>
  Math.sign(overshoot) * (1 - 1 / ((Math.abs(overshoot) * c) / dimension + 1)) * dimension;
const clamp = (v, a, b) => Math.min(b, Math.max(a, v));
const nearest = (v, list) => list.reduce((best, x) => (Math.abs(x - v) < Math.abs(best - v) ? x : best));

// Pointer-down feedback: scale on press, spring back (slight bounce) on release.
function pressable(el, scale = 0.96) {
  const s = new Spring(1, v => { el.style.transform = v === 1 ? '' : `scale(${v})`; }, 0.001);
  const down = e => { if (e.button > 0) return; el.classList.add('is-pressed'); s.to(scale, PRESS); };
  const up = () => { el.classList.remove('is-pressed'); s.to(1, RELEASE); };
  el.addEventListener('pointerdown', down);
  el.addEventListener('pointerup', up);
  el.addEventListener('pointercancel', up);
  el.addEventListener('pointerleave', up);
  return { release: up };
}

// Materialize: blur + scale + opacity, driven by one progress spring (0 hidden, 1 shown).
function materialize(el, onHidden) {
  const s = new Spring(0, p => {
    el.style.opacity = p;
    const blur = (1 - p) * 8;
    el.style.filter = blur > 0.05 ? `blur(${blur}px)` : '';
    el.dataset.p = p;
    if (el._place) el._place(p);
    if (p === 0 && s.target === 0 && onHidden) onHidden();
  }, 0.002);
  return s;
}

// ------------------------------------------------------------------ helpers

const $ = sel => document.querySelector(sel);
const $$ = sel => Array.from(document.querySelectorAll(sel));
const h = (tag, cls, text) => {
  const e = document.createElement(tag);
  if (cls) e.className = cls;
  if (text != null) e.textContent = text;
  return e;
};
const icon = (id, cls = 'i') => {
  const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  svg.setAttribute('class', cls);
  svg.setAttribute('aria-hidden', 'true');
  const use = document.createElementNS('http://www.w3.org/2000/svg', 'use');
  use.setAttribute('href', `#${id}`);
  svg.append(use);
  return svg;
};
const deskNumber = name => (name.match(/(\d+)$/) || [, name])[1];
const numOf = name => { const m = name.match(/(\d+)$/); return m ? parseInt(m[1], 10) : 9999; };
const byNumber = (a, b) => (numOf(a.name) - numOf(b.name)) || a.name.localeCompare(b.name);
const typing = () => /^(INPUT|TEXTAREA|SELECT)$/.test((document.activeElement || {}).tagName || '');

async function api(path, body) {
  const opts = body === undefined ? {} : {
    method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body),
  };
  const r = await fetch(path, Object.assign({ credentials: 'same-origin' }, opts));
  if (r.status === 401) { showLogin(); throw new Error('auth'); }
  const ct = r.headers.get('Content-Type') || '';
  const data = ct.includes('json') ? await r.json() : {};
  if (!r.ok) throw new Error(data.error || data.msg || `The panel answered with HTTP ${r.status}.`);
  return data;
}

function toast(text, kind = '') {
  const el = h('div', `toast ${kind}`);
  if (kind) el.append(h('span', 'mark', kind === 'ok' ? '✓' : '!'));
  el.append(h('span', '', text));
  $('#toasts').prepend(el);
  const s = new Spring(0, p => {
    el.style.opacity = p;
    el.style.transform = `translateY(${(1 - p) * -10}px) scale(${0.97 + 0.03 * p})`;
    if (p === 0 && s.target === 0) el.remove();
  }, 0.002);
  s.to(1, MOVE);
  setTimeout(() => s.to(0, MOVE), kind === 'err' ? 7000 : 3500);
}

// Action names follow the controls that start them ("Restart…" produces "Restart").
const LABELS = {
  net_on: 'Internet on', net_off: 'Internet off', whitelist: 'Allowed websites',
  apps_block: 'App installs blocked', apps_allow: 'App installs allowed', msg: 'Message',
  logout: 'Log out student', reset: 'Reset profile', snapshot: 'Save profile as template',
  reboot: 'Restart', poweroff: 'Shut down', update: 'Update system',
  agent_update: 'Update agent', remove: 'Remove from panel', apps_sync: 'Send programs',
  exec: 'Terminal', send_file: 'Send file', open_url: 'Open website', blank: 'Blank screen',
  unblank: 'Unblank screen', close_apps: 'Close all apps', restrict: 'Student access', lesson: 'Lesson',
};

// Student access switches. Agent field restrict[key]: true = blocked. Defaults as the agent's.
const ACCESS = [
  ['settings', 'Settings'], ['terminal', 'Terminal'], ['taskmgr', 'Task Manager'],
  ['regedit', 'Registry Editor'], ['run', 'Run Dialog'], ['winkeys', 'Windows Key'], ['usb', 'USB Drives'],
];
const ACCESS_DEFAULT = { settings: true, terminal: false, taskmgr: false, regedit: true, run: false, winkeys: true, usb: false };
const blockedOf = (x, key) => { const r = x.restrict || {}; return key in r ? !!r[key] : ACCESS_DEFAULT[key]; };

function jobLabel(j) {
  if (j.action === 'restrict') {
    const a = ACCESS.find(([k]) => k === (j.args || {}).key);
    return `${a ? a[1] : 'Access'} ${(j.args || {}).blocked ? 'blocked' : 'allowed'}`;
  }
  if (j.action === 'lesson') return `${j.args.title || 'Lesson'}: ${(j.args.label || '').replace('…', '')}`;
  if (j.action === 'exec') return (j.args.script || '').split('\n')[0].slice(0, 80) || 'Terminal';
  if (j.action === 'send_file' || j.action === 'apps_sync') return `${LABELS[j.action]}${j.args.name || j.args.program ? ': ' + (j.args.name || j.args.program) : ''}`;
  return LABELS[j.action] || j.action;
}

// [title, message, confirm label, destructive?]
const CONFIRM = {
  reset: ['Reset student profile?', 'Student files are deleted.', 'Reset', true],
  poweroff: ['Shut down?', '', 'Shut Down', true],
  reboot: ['Restart?', '', 'Restart', true],
  logout: ['Log out student?', '', 'Log Out', true],
  close_apps: ['Close all apps?', 'Unsaved work is lost.', 'Close', true],
  snapshot: ['Save profile as template?', '', 'Save', false],
  remove: ['Remove from panel?', '', 'Remove', true],
  update: ['Update system?', '', 'Update', false],
};

// ------------------------------------------------------------------ state

let hosts = [];
let serverLocal = false;   // the panel is open on the Mac it runs on
const selected = new Set();
const overrides = new Map(); // name -> {fields, until}: optimistic state until polling confirms
const myJobs = new Set();
let jobsCache = [];
let currentView = 'room';

const effective = x => {
  const o = overrides.get(x.name);
  return o && o.until > Date.now() ? Object.assign({}, x, o.fields) : x;
};
const override = (names, fields) => names.forEach(n => {
  const o = overrides.get(n);
  const base = o && o.until > Date.now() ? o.fields : {};
  overrides.set(n, { fields: Object.assign({}, base, fields), until: Date.now() + 8000 });
});
const hostByName = n => hosts.find(x => x.name === n);
const scopeNames = () => (selected.size ? hosts.filter(x => selected.has(x.name)) : hosts).map(x => x.name);
const onlineIn = names => names.filter(n => (hostByName(n) || {}).online);

// ------------------------------------------------------------------ sign-in

function showLogin() {
  $('#app').hidden = true;
  $('#login').hidden = false;
  $('#loginForm input').focus();
}
$('#loginForm').addEventListener('submit', async e => {
  e.preventDefault();
  try {
    await api('/api/login', { password: e.target.password.value });
    e.target.password.value = '';
    $('#login').hidden = true;
    $('#loginErr').hidden = true;
    start();
  } catch (err) {
    $('#loginErr').hidden = false;
  }
});

// ------------------------------------------------------------------ navigation

const TITLES = { room: 'Room', screens: 'Screens', lessons: 'Lessons', journal: 'Journal', terminal: 'Terminal', activity: 'Activity', setup: 'Setup' };
function showView(name) {
  if (name === currentView) return;
  currentView = name;
  history.replaceState(null, '', name === 'room' ? location.pathname : `#${name}`);
  $$('#nav button').forEach(b => {
    if (b.dataset.view === name) b.setAttribute('aria-current', 'page'); else b.removeAttribute('aria-current');
  });
  $('#viewTitle').textContent = TITLES[name];
  $('#roomTools').hidden = name !== 'room';
  $('#app').classList.toggle('no-inspector', name !== 'room');
  for (const v of $$('main .view')) {
    const on = v.dataset.view === name;
    v.hidden = !on;
    if (on) {
      const s = new Spring(0, p => {
        v.style.opacity = p === 1 ? '' : p;
        v.style.transform = p === 1 ? '' : `translateY(${(1 - p) * 6}px)`;
      }, 0.002);
      s.to(1, MOVE);
    }
  }
  renderToolbar();
  if (name === 'screens') refreshShots();
  if (name === 'activity') { refreshJobs(); watchJobs(); }
  if (name === 'lessons') { renderLessonPick(); loadLessons(); refreshJobs(); watchJobs(); }
  if (name === 'terminal') { renderTerm(); loadSnippets(); refreshJobs(); watchJobs(); setTimeout(() => $('#termText').focus(), 30); }
  if (name === 'setup') refreshSetup();
  if (name === 'journal') journalOpen();
}
$$('#nav button').forEach(b => b.addEventListener('click', () => showView(b.dataset.view)));
$$('[data-goto]').forEach(b => b.addEventListener('click', () => showView(b.dataset.goto)));

function renderToolbar() {
  const online = hosts.filter(x => x.online).length;
  $('#online').textContent = hosts.length ? `${online} of ${hosts.length} online` : 'No computers';
  $('#sideStatus .dot').classList.toggle('on', online > 0);
  const running = jobsCache.filter(j => Object.values(j.hosts).some(e => e.state === 'running')).length;
  $('#runCount').hidden = !running;
  $('#runCount').textContent = running;
  $('#viewSub').textContent =
    currentView === 'room' ? (hosts.length ? `${online} of ${hosts.length} online` : '') :
    currentView === 'activity' ? (running ? `${running} running` : '') :
    currentView === 'terminal' || currentView === 'lessons' ? (hosts.length ? `${online} of ${hosts.length} online` : '') : '';
}

// ------------------------------------------------------------------ switches

function makeSwitch(el, onCommit) {
  const thumb = el.querySelector('.thumb');
  const TRAVEL = 16; // 38 track - 18 thumb - 2 * 2 inset
  let value = false;  // true | false | null (mixed)
  let busyUntil = 0;
  const s = new Spring(0, p => {
    const shown = p < 0 ? rubber(p * TRAVEL, 10) : p > 1 ? TRAVEL + rubber((p - 1) * TRAVEL, 10) : p * TRAVEL;
    thumb.style.transform = `translateX(${shown}px)`;
    el.style.setProperty('--p', clamp(p, 0, 1).toFixed(3));
  }, 0.002);
  const vt = new VelocityTracker();
  let startX = 0, startP = 0, dragging = false, down = false;

  function commit(next) {
    busyUntil = Date.now() + 8000;
    value = next;
    el.classList.remove('mixed');
    el.setAttribute('aria-checked', String(next));
    onCommit(next);
  }
  el.addEventListener('pointerdown', e => {
    if (e.button > 0 || el.disabled) return;
    el.setPointerCapture(e.pointerId);
    down = true; dragging = false; startX = e.clientX; startP = s.value;
    vt.reset(); vt.add(e.clientX);
  });
  el.addEventListener('pointermove', e => {
    if (!down) return;
    vt.add(e.clientX);
    const dx = e.clientX - startX;
    if (!dragging && Math.abs(dx) > 3) dragging = true;
    if (dragging) s.jump(startP + dx / TRAVEL);
  });
  const finish = e => {
    if (!down) return;
    down = false;
    if (!dragging) { // click: a mixed switch goes to the restrictive side (off)
      const next = value === null ? false : !value;
      s.to(next ? 1 : 0, RELEASE);
      commit(next);
      return;
    }
    const v = vt.get() / TRAVEL;
    const next = s.value + project(vt.get()) / TRAVEL > 0.5;
    s.to(next ? 1 : 0, { response: 0.3, damping: Math.abs(v) > 6 ? 0.7 : 1, velocity: v });
    if (e.type !== 'pointercancel' && next !== value) commit(next);
  };
  el.addEventListener('pointerup', finish);
  el.addEventListener('pointercancel', finish);
  el.addEventListener('keydown', e => {
    if (e.key !== ' ' && e.key !== 'Enter') return;
    e.preventDefault();
    if (el.disabled) return;
    const next = value === null ? false : !value;
    s.to(next ? 1 : 0, MOVE);
    commit(next);
  });
  el.addEventListener('click', e => e.preventDefault());

  return {
    set(v, force) { // from polling; ignored while the person's own change is in flight
      if (!force && (down || Date.now() < busyUntil)) return;
      if (v === value && !force) return;
      value = v;
      el.classList.toggle('mixed', v === null);
      el.setAttribute('aria-checked', v === null ? 'mixed' : String(v));
      s.to(v === null ? 0.5 : v ? 1 : 0, MOVE);
    },
    release() { busyUntil = 0; },
  };
}

const netSwitch = makeSwitch($('#netSwitch'), on => scopeAction(on ? 'net_on' : 'net_off'));
const appsSwitch = makeSwitch($('#appsSwitch'), on => scopeAction(on ? 'apps_allow' : 'apps_block'));

// ------------------------------------------------------------------ room

const desksEl = $('#desks');
const desks = new Map(); // name -> desk
let order = [];          // names by computer number

function createDesk(name) {
  const el = h('div', 'desk');
  el.dataset.name = name;
  el.tabIndex = 0;
  el.setAttribute('role', 'option');
  const num = h('div', 'num', deskNumber(name));
  const corner = h('div', 'corner');
  const spin = h('span', 'spinner'); spin.hidden = true;
  const dot = h('span', 'dot');
  const check = h('span', 'check');
  corner.append(spin, dot, check);
  const who = h('div', 'who');
  const flags = h('div', 'flags');
  el.append(corner, num, who, flags);

  const d = { name, el, who, flags, dot, spin };
  d.S = new Spring(1, v => { el.style.transform = Math.abs(v - 1) < 0.0005 ? '' : `scale(${v})`; }, 0.0005);
  d.O = new Spring(0, v => { el.style.opacity = v === 1 ? '' : v; }, 0.002);
  d.O.to(1, MOVE);
  d.S.jump(0.96); d.S.to(1, MOVE);

  el.addEventListener('keydown', e => {
    if (e.key === ' ' || e.key === 'Enter') { e.preventDefault(); toggleSel(name); }
  });
  desks.set(name, d);
  return d;
}

function renderDesk(d, x) {
  const e = effective(x);
  d.el.classList.toggle('off', !e.online);
  d.el.classList.toggle('sel', selected.has(d.name));
  d.el.setAttribute('aria-selected', String(selected.has(d.name)));
  d.dot.classList.toggle('on', !!e.online);
  d.dot.classList.toggle('weak', !!e.online && e.ssh === false);
  d.who.textContent = !e.online ? 'Off' : e.ssh === false ? 'Reconnecting…' : e.user ? e.user : 'No one signed in';
  const busy = jobsCache.some(j => (j.hosts[d.name] || {}).state === 'running');
  d.spin.hidden = !busy;
  // Show exceptions only: a desk with no flags is an ordinary, open computer.
  d.flags.replaceChildren();
  if (e.online && e.net === 'off') {
    const wl = (e.whitelist || '').split(' ').filter(Boolean).length;
    const f = h('span', 'flag'); f.append(icon('i-globe-off'), h('span', '', wl ? `No internet · ${wl}` : 'No internet'));
    f.title = wl ? `No internet. Allowed: ${e.whitelist}` : 'No internet';
    d.flags.append(f);
  }
  if (e.online && e.lock === 'on') {
    const f = h('span', 'flag'); f.append(icon('i-lock'), h('span', '', 'Installs blocked'));
    f.title = 'App installs blocked';
    d.flags.append(f);
  }
  if (e.online) {
    const changed = ACCESS.filter(([k]) => blockedOf(e, k) && !ACCESS_DEFAULT[k]).map(([, l]) => l);
    if (changed.length) {
      const f = h('span', 'flag'); f.append(icon('i-shield'), h('span', '', changed.length > 1 ? `${changed.length} blocked` : `${changed[0]} blocked`));
      f.title = `Blocked: ${changed.join(', ')}`;
      d.flags.append(f);
    }
  }
  const parts = [d.name, e.online ? 'online' : 'off', e.user && `user ${e.user}`, e.ip,
    e.mem != null && `memory ${e.mem}%`, e.disk != null && `disk ${e.disk}%`, e.agent_error && 'agent error'].filter(Boolean);
  d.el.title = parts.join(' · ');
  d.el.setAttribute('aria-label', `Computer ${deskNumber(d.name)}, ${d.who.textContent}${e.net === 'off' ? ', no internet' : ''}${e.lock === 'on' ? ', installs blocked' : ''}`);
}

function renderRoom() {
  const names = new Set(hosts.map(x => x.name));
  for (const [n, d] of desks) if (!names.has(n)) { d.el.remove(); desks.delete(n); selected.delete(n); }
  const ordered = hosts.slice().sort(byNumber);
  order = ordered.map(x => x.name);
  ordered.forEach((x, i) => {
    const d = desks.get(x.name) || createDesk(x.name);
    if (desksEl.children[i] !== d.el) desksEl.insertBefore(d.el, desksEl.children[i] || null);
    renderDesk(d, x);
  });
  $('#empty').hidden = hosts.length > 0;
  $('#roomWrap').hidden = hosts.length === 0;
}

$('#selectAllBtn').addEventListener('click', () => selectAll());

// One class-wide change ripples from computer 1 onward, so the scope is visible.
function ripple(names, fields) {
  for (const n of names) {
    const delay = reduced ? 0 : Math.max(0, order.indexOf(n)) * 18;
    setTimeout(() => {
      override([n], typeof fields === 'function' ? fields(n) : fields);
      const d = desks.get(n), x = hostByName(n);
      if (!d || !x) return;
      renderDesk(d, x);
      d.S.to(1, { velocity: -0.9, response: 0.32, damping: 0.55 });
    }, delay);
  }
}

// ------------------------------------------------------------------ selection, lasso, drag

function toggleSel(name) {
  if (selected.has(name)) selected.delete(name); else selected.add(name);
  selectionChanged();
}
function selectAll() {
  hosts.forEach(x => selected.add(x.name));
  selectionChanged();
}
function selectionChanged() {
  for (const [n, d] of desks) {
    d.el.classList.toggle('sel', selected.has(n));
    d.el.setAttribute('aria-selected', String(selected.has(n)));
  }
  renderInspector(true);
  if (currentView === 'terminal') renderTerm();
  if (currentView === 'lessons') renderLessonPick();
}

(function roomPointer() {
  const wrap = $('#roomWrap');
  const box = $('#lasso');
  let start = null, lassoOn = false, base = null, deskDown = null;

  wrap.addEventListener('pointerdown', e => {
    if (e.button > 0) return;
    const el = e.target.closest('.desk');
    deskDown = el ? desks.get(el.dataset.name) : null;
    start = { x: e.clientX, y: e.clientY, id: e.pointerId, type: e.pointerType };
    lassoOn = false;
    if (deskDown) deskDown.S.to(0.97, PRESS);
  });

  window.addEventListener('pointermove', e => {
    if (!start || e.pointerId !== start.id) return;
    const dx = e.clientX - start.x, dy = e.clientY - start.y;
    if (start.type !== 'mouse') return;
    if (!lassoOn && Math.hypot(dx, dy) > 10) { // lasso wins over the press after 10 px
      lassoOn = true;
      if (deskDown) deskDown.S.to(1, RELEASE);
      base = (e.shiftKey || e.metaKey) ? new Set(selected) : new Set();
      box.hidden = false;
    }
    if (!lassoOn) return;
    const wr = wrap.getBoundingClientRect();
    const x1 = Math.min(start.x, e.clientX), y1 = Math.min(start.y, e.clientY);
    const x2 = Math.max(start.x, e.clientX), y2 = Math.max(start.y, e.clientY);
    Object.assign(box.style, { left: `${x1 - wr.left}px`, top: `${y1 - wr.top}px`, width: `${x2 - x1}px`, height: `${y2 - y1}px` });
    selected.clear();
    base.forEach(n => selected.add(n));
    for (const [n, d] of desks) {
      const r = d.el.getBoundingClientRect();
      if (r.right > x1 && r.left < x2 && r.bottom > y1 && r.top < y2) selected.add(n);
    }
    selectionChanged();
  });

  const end = e => {
    if (!start || e.pointerId !== start.id) return;
    if (!lassoOn && deskDown) {
      deskDown.S.to(1, RELEASE);
      if (e.type === 'pointerup' && deskDown.el.contains(e.target)) toggleSel(deskDown.name);
    } else if (!lassoOn && !deskDown && e.type === 'pointerup' && !e.target.closest('button')) {
      if (selected.size) { selected.clear(); selectionChanged(); } // click on empty floor clears
    }
    box.hidden = true;
    start = null; lassoOn = false; deskDown = null;
  };
  window.addEventListener('pointerup', end);
  window.addEventListener('pointercancel', end);
})();

// ------------------------------------------------------------------ inspector

function aggregate(names, field, onValue) {
  const vals = names.map(hostByName).filter(x => x && x.online).map(x => effective(x)[field]).filter(Boolean);
  if (!vals.length) return { v: false, n: 0, on: 0 };
  const on = vals.filter(v => v === onValue).length;
  return { v: on === vals.length ? true : on === 0 ? false : null, n: vals.length, on };
}
function aggregateBy(names, isOn) {
  const vals = names.map(hostByName).filter(x => x && x.online).map(x => isOn(effective(x)));
  if (!vals.length) return { v: false, n: 0, on: 0 };
  const on = vals.filter(Boolean).length;
  return { v: on === vals.length ? true : on === 0 ? false : null, n: vals.length, on };
}
const describe = (a, onText, offText) =>
  !a.n ? 'No computers online'
    : a.n === 1 ? (a.v ? onText : offText)
    : a.v === true ? `${onText} on all ${a.n}` : a.v === false ? `${offText} on all ${a.n}` : `${onText} on ${a.on} of ${a.n}`;

function renderInspector(force) {
  const names = scopeNames();
  const online = onlineIn(names).length;
  $('#scopeTitle').textContent = !selected.size ? 'Whole Class'
    : selected.size === 1 ? `Computer ${deskNumber(names[0])}` : `${selected.size} Computers`;
  $('#scopeSub').textContent = `${online} of ${names.length} online`;
  $('#clearSel').hidden = !selected.size;
  const net = aggregate(names, 'net', 'on');
  const apps = aggregate(names, 'lock', 'off');
  netSwitch.set(net.v, force);
  appsSwitch.set(apps.v, force);
  $('#netSwitch').disabled = $('#appsSwitch').disabled = !online;
  $('#netSub').textContent = describe(net, 'On', 'Off');
  $('#appsSub').textContent = describe(apps, 'Allowed', 'Blocked');
  const lists = new Set(names.map(hostByName).filter(x => x && x.online).map(x => effective(x).whitelist || ''));
  const only = lists.size === 1 ? [...lists][0] : null;
  $('#wlSub').textContent = lists.size > 1 ? 'Different on these computers'
    : only ? only.split(' ').join(', ') : 'None';
  for (const [key, a] of accessSwitches) {
    const agg = aggregateBy(names, x => !blockedOf(x, key));
    a.sw.set(agg.v, force);
    a.btn.disabled = !online;
    a.sub.textContent = describe(agg, 'Allowed', 'Blocked');
  }
}

// Student access rows: switch on = the student may use it.
const accessSwitches = new Map();
for (const [key, label] of ACCESS) {
  const row = h('div', 'row');
  const text = h('div', 'row-text');
  const sub = h('div', 'secondary small');
  text.append(h('div', '', label), sub);
  const btn = h('button', 'switch');
  btn.setAttribute('role', 'switch');
  btn.setAttribute('aria-checked', 'false');
  btn.setAttribute('aria-label', label);
  btn.append(h('span', 'thumb'));
  row.append(h('span', 'i-spacer'), text, btn);
  $('#accessList').append(row);
  const sw = makeSwitch(btn, on => {
    const names = onlineIn(scopeNames());
    if (names.length) ripple(names, n => ({ restrict: Object.assign({}, effective(hostByName(n)).restrict || {}, { [key]: !on }) }));
    doAction('restrict', names, { key, blocked: !on }).then(ok => { if (!ok) { sw.release(); renderInspector(true); } });
  });
  accessSwitches.set(key, { sw, btn, sub });
}
$('#clearSel').addEventListener('click', () => { selected.clear(); selectionChanged(); });

// Panes inside the inspector: actions <-> form.
const actionsPane = $('#actionsPane');
const formPane = $('#formPane');
let formKind = null;
function showPane(which) {
  const show = which === 'form' ? formPane : actionsPane;
  const hide = which === 'form' ? actionsPane : formPane;
  hide.hidden = true;
  if (!show.hidden) return;
  show.hidden = false;
  const s = materialize(show);
  show._place = p => { show.style.transform = p === 1 ? '' : `translateX(${(1 - p) * (which === 'form' ? 12 : -12)}px)`; };
  s.to(1, MOVE);
}
const FORMS = {
  msg: { title: s => `Message to ${s}`, placeholder: 'Save your work.', submit: 'Send', rows: 4 },
  whitelist: { title: s => `Allowed websites for ${s}`, placeholder: 'scratch.mit.edu\npython.org', submit: 'Save', rows: 6 },
  url: { title: s => `Open website on ${s}`, placeholder: 'scratch.mit.edu', submit: 'Open', rows: 2 },
  blank: { title: s => `Blank screen on ${s}`, placeholder: 'Look at the teacher', submit: 'Blank', rows: 2 },
  file: { title: s => `Send file to ${s}`, submit: 'Send' },
};
const formMemory = {};
let shareFile = null;   // {src, name} after upload
function openForm(kind) {
  formKind = kind;
  const f = FORMS[kind];
  const first = hostByName(onlineIn(scopeNames())[0] || '') || {};
  const scope = selected.size ? `${selected.size} selected` : 'the whole class';
  $('#formTitle').textContent = f.title(scope);
  $('#formSubmit').textContent = f.submit;
  $('#formText').hidden = kind === 'file';
  $('#formFile').hidden = kind !== 'file';
  $('#formText').placeholder = f.placeholder || '';
  $('#formText').rows = f.rows || 4;
  $('#formText').value = kind === 'whitelist'
    ? (effective(first).whitelist || '').split(' ').filter(Boolean).join('\n')
    : kind === 'blank' ? (formMemory.blank != null ? formMemory.blank : f.placeholder) : (formMemory[kind] || '');
  if (kind === 'file') { shareFile = null; $('#fileLink').value = ''; $('#fileState').textContent = 'Choose a file'; $('#fileBar').style.width = '0'; }
  showPane('form');
  setTimeout(() => (kind === 'file' ? $('#fileLink') : $('#formText')).focus(), 30);
}
$('#formBack').addEventListener('click', () => showPane('actions'));
formPane.addEventListener('submit', async e => {
  e.preventDefault();
  const text = $('#formText').value.trim();
  const names = onlineIn(scopeNames());
  let ok = false;
  if (formKind === 'msg') {
    if (!text) { $('#formText').focus(); return; }
    ok = await doAction('msg', names, { text });
  } else if (formKind === 'whitelist') {
    ok = await doAction('whitelist', names, { domains: text });
    if (ok) override(names, { whitelist: text.split(/[\s,]+/).filter(Boolean).join(' ') });
  } else if (formKind === 'url') {
    if (!text) { $('#formText').focus(); return; }
    ok = await doAction('open_url', names, { url: text });
  } else if (formKind === 'blank') {
    ok = await doAction('blank', names, { text });
  } else if (formKind === 'file') {
    const link = $('#fileLink').value.trim();
    let src = shareFile;
    if (link) {
      let base = link.split(/[?#]/)[0].split('/').pop() || '';
      try { base = decodeURIComponent(base); } catch (err) { /* keep it encoded */ }
      base = base || 'download';
      src = { src: link, name: base.replace(/[\\/:*?"<>|]/g, '_') };
    }
    if (!src) { toast('Choose a file or paste a link.', 'err'); return; }
    ok = await doAction('send_file', names, src);
  }
  if (!ok) return;
  if (formKind !== 'whitelist' && formKind !== 'file') formMemory[formKind] = formKind === 'blank' ? text : '';
  showPane('actions');
  renderInspector(true);
});
function uploadShare(file) {
  if (!file) return;
  shareFile = null;
  const xhr = new XMLHttpRequest();
  xhr.open('POST', `/api/share/upload?name=${encodeURIComponent(file.name)}`);
  xhr.upload.onprogress = e => { if (e.lengthComputable) $('#fileBar').style.width = `${(e.loaded / e.total) * 100}%`; };
  xhr.onload = () => {
    if (xhr.status === 200) {
      shareFile = JSON.parse(xhr.responseText);
      $('#fileState').textContent = shareFile.name;
    } else { $('#fileState').textContent = 'Choose a file'; toast('Upload failed.', 'err'); }
  };
  xhr.onerror = () => { $('#fileState').textContent = 'Choose a file'; toast('Upload stopped.', 'err'); };
  $('#fileState').textContent = `Uploading ${file.name}…`;
  xhr.send(file);
}
$('#fileInput').addEventListener('change', e => { uploadShare(e.target.files[0]); e.target.value = ''; });
const fileDrop = $('#fileDrop');
fileDrop.addEventListener('dragover', e => { e.preventDefault(); fileDrop.classList.add('over'); });
fileDrop.addEventListener('dragleave', () => fileDrop.classList.remove('over'));
fileDrop.addEventListener('drop', e => { e.preventDefault(); fileDrop.classList.remove('over'); uploadShare(e.dataTransfer.files[0]); });
$$('[data-form]').forEach(b => b.addEventListener('click', () => openForm(b.dataset.form)));
$$('[data-act]').forEach(b => {
  pressable(b, 0.985);
  b.addEventListener('click', () => doAction(b.dataset.act, onlineIn(scopeNames())));
});

function scopeAction(action) {
  const names = onlineIn(scopeNames());
  const fields = { net_on: { net: 'on' }, net_off: { net: 'off' }, apps_allow: { lock: 'off' }, apps_block: { lock: 'on' } }[action];
  if (names.length) ripple(names, fields);
  doAction(action, names).then(ok => { if (!ok) { netSwitch.release(); appsSwitch.release(); renderInspector(true); } });
}

// ------------------------------------------------------------------ alert dialog

const dialog = $('#dialog');
const scrim = $('#scrim');
let dialogResolve = null;
const dialogS = materialize(dialog, () => { dialog.hidden = true; });
dialog._place = p => {
  dialog.style.transform = `translate(-50%, -50%) scale(${0.95 + 0.05 * p})`;
  scrim.style.opacity = p;
};
function confirmDialog(title, text, ok, destructive, input) {
  $('#dlgTitle').textContent = title;
  $('#dlgText').textContent = text;
  $('#dlgText').hidden = !text;
  const inp = $('#dlgInput');
  inp.hidden = input == null;
  inp.value = input || '';
  const okBtn = $('#dlgOk');
  okBtn.textContent = ok;
  okBtn.className = `btn ${destructive ? 'destructive-fill' : 'prominent'}`;
  dialog.hidden = false;
  scrim.classList.add('live');
  dialogS.to(1, MOVE);
  if (input != null) setTimeout(() => { inp.focus(); inp.select(); }, 30);
  else (destructive ? $('#dlgCancel') : okBtn).focus(); // never default to the destructive choice
  return new Promise(res => { dialogResolve = res; });
}
function closeDialog(result) {
  if (!dialogResolve) return;
  dialogResolve(result && !$('#dlgInput').hidden ? $('#dlgInput').value.trim() : result);
  dialogResolve = null;
  dialogS.to(0, MOVE);
  scrim.classList.remove('live');
}
$('#dlgOk').addEventListener('click', () => closeDialog(true));
$('#dlgCancel').addEventListener('click', () => closeDialog(false));
$('#dlgInput').addEventListener('keydown', e => { if (e.key === 'Enter') { e.preventDefault(); closeDialog(true); } });

// ------------------------------------------------------------------ actions

async function doAction(action, names, args) {
  if (!names.length) { toast('None of these computers are online.', 'err'); return false; }
  if (CONFIRM[action]) {
    const [t, txt, ok, destructive] = CONFIRM[action];
    const count = names.length === 1 ? `Computer ${deskNumber(names[0])}` : `${names.length} computers`;
    if (!(await confirmDialog(t, txt ? `${count}. ${txt}` : `${count}.`, ok, destructive))) return false;
  }
  try {
    if (action === 'remove') {
      await api('/api/hosts/remove', { hosts: names });
      names.forEach(n => selected.delete(n));
      selectionChanged();
      await poll();
      return true;
    }
    const r = await api('/api/action', { action, hosts: names, args: args || {} });
    myJobs.add(r.job);
    if (action !== 'exec' && action !== 'lesson') toast(`${LABELS[action]}: ${names.length} computer${names.length > 1 ? 's' : ''}…`);
    watchJobs();
    return r.job;
  } catch (err) {
    if (err.message !== 'auth') toast(err.message, 'err');
    return false;
  }
}

// ------------------------------------------------------------------ activity

let jobsTimer = 0;
async function refreshJobs() {
  try { jobsCache = (await api('/api/jobs')).jobs; } catch (e) { return; }
  for (const j of jobsCache) {
    if (!myJobs.has(j.id)) continue;
    const states = Object.values(j.hosts).map(e => e.state);
    if (states.includes('running')) continue;
    myJobs.delete(j.id);
    const bad = states.filter(s => s === 'fail').length;
    if (j.action !== 'exec' && j.action !== 'lesson') toast(bad ? `${jobLabel(j)}: failed on ${bad} of ${states.length}. See Activity.` : `${jobLabel(j)}: done.`, bad ? 'err' : 'ok');
  }
  if (currentView === 'activity') renderJobs();
  if (currentView === 'terminal') renderTermOut();
  if (currentView === 'lessons') renderLessonOut();
  for (const d of desks.values()) d.spin.hidden = !jobsCache.some(j => (j.hosts[d.name] || {}).state === 'running');
  renderToolbar();
}
function watchJobs() {
  if (jobsTimer) return;
  jobsTimer = setInterval(async () => {
    await refreshJobs();
    const anyRunning = jobsCache.some(j => Object.values(j.hosts).some(e => e.state === 'running'));
    if (!anyRunning && !myJobs.size && !['activity', 'terminal', 'lessons'].includes(currentView)) { clearInterval(jobsTimer); jobsTimer = 0; }
  }, 1500);
}
const openJobs = new Set();
function jobCard(j) {
  const d = h('details', 'job');
  d.open = openJobs.has(j.id);
  d.addEventListener('toggle', () => { if (d.open) openJobs.add(j.id); else openJobs.delete(j.id); });
  const states = Object.values(j.hosts).map(e => e.state);
  const run = states.filter(s => s === 'running').length;
  const bad = states.filter(s => s === 'fail').length;
  const sum = h('summary');
  if (run) sum.append(h('span', 'spinner'));
  sum.append(h('strong', j.action === 'exec' ? 'mono-title' : '', jobLabel(j)), h('span', 'secondary', `${states.length} computer${states.length > 1 ? 's' : ''}`));
  sum.append(h('span', `state ${run ? '' : bad ? 'fail' : 'ok'}`, run ? `${run} running` : bad ? `${bad} failed` : 'Done'));
  sum.append(h('span', 'when', new Date(j.started * 1000).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit', second: '2-digit' })));
  d.append(sum);
  const entries = Object.entries(j.hosts).sort((a, b) => numOf(a[0]) - numOf(b[0]));
  for (const [n, e] of entries) {
    const head = h('div', 'hostlog-head');
    head.append(h('span', '', `Computer ${deskNumber(n)}`), h('span', `state ${e.state === 'ok' ? 'ok' : e.state === 'fail' ? 'fail' : ''}`, e.state === 'running' ? 'Running' : e.state === 'ok' ? 'Done' : 'Failed'));
    d.append(head);
    if (e.log.length) d.append(h('pre', '', e.log.join('\n')));
  }
  return d;
}
function renderJobs() {
  const box = $('#jobs');
  if (!jobsCache.length) {
    const e = h('div', 'empty');
    e.append(icon('i-activity', 'i big'), h('h2', '', 'Nothing yet'));
    box.replaceChildren(e);
    box._sig = '';
    return;
  }
  const sig = JSON.stringify(jobsCache);
  if (box._sig === sig) return;   // unchanged: keep the text selection
  box._sig = sig;
  keepScroll(box, () => box.replaceChildren(...jobsCache.map(jobCard)));
}
// Re-rendering a list must not jump the page or lose scroll inside an open log.
function keepScroll(box, fn) {
  const inner = new Map();
  box.querySelectorAll('details').forEach((d, i) => d.querySelectorAll('pre').forEach((p, k) => inner.set(`${i}:${k}`, [p.scrollTop, p.scrollHeight - p.scrollTop - p.clientHeight < 4])));
  fn();
  box.querySelectorAll('details').forEach((d, i) => d.querySelectorAll('pre').forEach((p, k) => {
    const v = inner.get(`${i}:${k}`);
    if (v) p.scrollTop = v[1] ? p.scrollHeight : v[0];
  }));
}

// ------------------------------------------------------------------ screens

const shotUrls = new Map();
let shotsTimer = 0;
async function refreshShots() {
  clearTimeout(shotsTimer);
  if (currentView !== 'screens') return;
  const box = $('#shots');
  const online = hosts.filter(x => x.online).sort(byNumber);
  const keep = new Set(online.map(x => x.name));
  for (const el of Array.from(box.children)) if (!keep.has(el.dataset.name)) el.remove();
  if (!online.length) {
    const e = h('div', 'empty');
    e.append(icon('i-screens', 'i big'), h('h2', '', 'No computers online'));
    box.replaceChildren(e);
  }
  await Promise.all(online.map(async (x, i) => {
    let tile = box.querySelector(`[data-name="${x.name}"]`);
    if (!tile) {
      box.querySelector('.empty')?.remove();
      tile = h('div', 'shot'); tile.dataset.name = x.name;
      const cap = h('div', 'cap'); cap.append(h('strong', '', `Computer ${deskNumber(x.name)}`), h('span', 'secondary', ''));
      tile.append(h('div', 'img', 'Loading…'), cap);
      pressable(tile, 0.985);
      tile.addEventListener('click', () => { const im = tile.querySelector('img'); if (im) zoomOpen(im); });
    }
    if (box.children[i] !== tile) box.insertBefore(tile, box.children[i] || null);
    tile.querySelector('.cap .secondary').textContent = x.user || '';
    if (!x.user) { tile.querySelector('.img').replaceChildren('No one signed in'); return; }
    try {
      // The enlarged screen asks for full resolution; the grid stays small and light.
      const big = !zoom.hidden && zoomSrc && zoomSrc === tile.querySelector('.img img');
      const r = await fetch(`/api/screen?name=${encodeURIComponent(x.name)}${big ? '&hd=1' : ''}`, { credentials: 'same-origin' });
      if (!r.ok) throw new Error();
      const url = URL.createObjectURL(await r.blob());
      // Update the picture in place: no flicker, and an enlarged screen stays live.
      let im = tile.querySelector('.img img');
      if (!im) { im = h('img'); im.alt = `Screen of computer ${deskNumber(x.name)}`; tile.querySelector('.img').replaceChildren(im); }
      im.src = url;
      if (zoomSrc === im && !zoom.hidden) zoomImg.src = url;
      if (shotUrls.has(x.name)) URL.revokeObjectURL(shotUrls.get(x.name));
      shotUrls.set(x.name, url);
    } catch (e) {
      if (!tile.querySelector('.img img')) tile.querySelector('.img').replaceChildren('Screen unavailable');
    }
  }));
  // Every second: computers send a fresh picture by themselves while this view is open.
  shotsTimer = setTimeout(refreshShots, 1000);
}

// Zoom grows the thumbnail into place and returns it along the same path.
const zoom = $('#zoom');
const zoomImg = zoom.querySelector('img');
let zoomSrc = null, zoomFrom = null, zoomTo = null;
const zoomS = new Spring(0, p => {
  if (!zoomFrom) return;
  const x = zoomFrom.left + (zoomTo.left - zoomFrom.left) * p;
  const y = zoomFrom.top + (zoomTo.top - zoomFrom.top) * p;
  const sc = (zoomFrom.width + (zoomTo.width - zoomFrom.width) * p) / zoomTo.width;
  zoomImg.style.transform = `translate(${x}px, ${y}px) scale(${sc})`;
  scrim.style.opacity = clamp(p, 0, 1);
  if (p === 0 && zoomS.target === 0) { zoom.hidden = true; if (zoomSrc) zoomSrc.style.visibility = ''; scrim.classList.remove('live'); }
}, 0.001);
function zoomOpen(img) {
  zoomSrc = img;
  zoomFrom = img.getBoundingClientRect();
  const ratio = zoomFrom.height / zoomFrom.width;
  const w = Math.min(window.innerWidth - 48, (window.innerHeight - 48) / ratio);
  zoomTo = { width: w, height: w * ratio, left: (window.innerWidth - w) / 2, top: (window.innerHeight - w * ratio) / 2 };
  zoomImg.src = img.src;
  zoomImg.alt = img.alt;
  zoomImg.style.width = `${zoomTo.width}px`;
  zoomImg.style.height = `${zoomTo.height}px`;
  zoom.hidden = false;
  img.style.visibility = 'hidden';
  scrim.classList.add('live');
  zoomS.to(1, MOVE);
}
function zoomClose() {
  if (zoom.hidden) return;
  if (zoomSrc && zoomSrc.isConnected) zoomFrom = zoomSrc.getBoundingClientRect();
  zoomS.to(0, MOVE);
}
zoomImg.addEventListener('click', zoomClose);
scrim.addEventListener('click', () => { if (dialogResolve) closeDialog(false); else zoomClose(); });

// ------------------------------------------------------------------ setup

async function refreshSetup() {
  try {
    const info = await api('/api/info');
    const box = $('#bootstrapCmds');
    box.replaceChildren();
    info.bootstrap.forEach(cmd => {
      const row = h('div', 'cmd');
      const btn = h('button', 'btn', 'Copy');
      btn.addEventListener('click', async () => {
        try { await navigator.clipboard.writeText(cmd); toast('Command copied.', 'ok'); } catch (e) { toast('Select the command and copy it with ⌘C.', 'err'); }
      });
      row.append(h('code', '', cmd), btn);
      box.append(row);
    });
    $('#setupDownload').href = info.setup_url;
    $('#setupLinks').replaceChildren(...info.setup_links.map(url => {
      const row = h('div', 'cmd');
      const btn = h('button', 'btn', 'Copy');
      btn.addEventListener('click', async () => {
        try { await navigator.clipboard.writeText(url); toast('Address copied.', 'ok'); } catch (e) { toast('Select the address and copy it with ⌘C.', 'err'); }
      });
      row.append(h('code', '', url), btn);
      return row;
    }));
  } catch (e) { return; }
  refreshApps();
  const rows = $('#hostRows');
  rows.replaceChildren();
  for (const x of hosts.slice().sort(byNumber)) {
    const tr = h('tr');
    tr.append(h('td', '', `Computer ${deskNumber(x.name)}`), h('td', '', x.ip), h('td', '', x.mac || '—'), h('td', '', x.agent ? `v${x.agent}` : '—'));
    const td = h('td');
    if (serverLocal) {
      const t = h('button', 'btn plain small', 'Terminal');
      t.addEventListener('click', () => openMacTerminal(x.name));
      td.append(t);
    }
    const b = h('button', 'btn plain small', 'Remove…');
    b.addEventListener('click', () => doAction('remove', [x.name]));
    td.append(b); tr.append(td); rows.append(tr);
  }
}

// Programs: installers that the panel sends to every computer.
const fmtSize = n => n >= 1073741824 ? `${(n / 1073741824).toFixed(1)} GB` : `${Math.max(1, Math.round(n / 1048576))} MB`;
let appsTimer = 0;
async function refreshApps() {
  clearTimeout(appsTimer);
  let r;
  try { r = await api('/api/apps'); } catch (e) { return; }
  const list = r.apps, dls = r.downloads || [];
  $('#appTable').hidden = !list.length && !dls.length;
  const dlRows = dls.map(d => {
    const tr = h('tr', 'dl');
    const pct = d.total ? `${Math.round((d.got / d.total) * 100)}%` : d.got ? fmtSize(d.got) : '…';
    const name = d.name || decodeURIComponent(d.url.split(/[?#]/)[0].split('/').pop() || d.url);
    const st = h('td', d.error ? 'error-text' : 'secondary', d.error ? d.error : `Downloading to Mac ${pct}`);
    st.colSpan = 3;
    const act = h('td');
    const b = h('button', 'btn plain small', d.error ? 'Dismiss' : 'Cancel');
    b.addEventListener('click', async () => { try { await api('/api/apps/cancel', { id: d.id }); } catch (e) { /* shown by api */ } refreshApps(); });
    act.append(b);
    tr.append(h('td', '', name), h('td', '', '—'), st, h('td', '', ''), act);
    return tr;
  });
  $('#appRows').replaceChildren(...dlRows, ...list.map(a => {
    const tr = h('tr');
    const opts = h('input');
    opts.value = a.args; opts.disabled = a.kind === 'zip';
    opts.placeholder = a.kind === 'zip' ? '—' : 'None';
    opts.setAttribute('aria-label', `Silent options for ${a.name}`);
    opts.addEventListener('change', async () => {
      try { await api('/api/apps/update', { id: a.id, args: opts.value }); toast('Saved.', 'ok'); }
      catch (err) { if (err.message !== 'auth') toast(err.message, 'err'); }
    });
    const send = h('button', 'btn plain small', 'Send');
    send.addEventListener('click', async () => {
      try { const r2 = await api('/api/apps/send', { id: a.id }); toast(`Sending to ${r2.sent} computer${r2.sent > 1 ? 's' : ''}.`, 'ok'); }
      catch (err) { if (err.message !== 'auth') toast(err.message, 'err'); }
    });
    const rm = h('button', 'btn plain small', 'Remove…');
    rm.addEventListener('click', async () => {
      if (!(await confirmDialog('Remove program?', `${a.name} is uninstalled from every computer.`, 'Remove', true))) return;
      try { const r2 = await api('/api/apps/remove', { id: a.id }); toast(r2.sent ? `Removing from ${r2.sent} computer${r2.sent > 1 ? 's' : ''}.` : 'Removed.', 'ok'); refreshApps(); }
      catch (err) { if (err.message !== 'auth') toast(err.message, 'err'); }
    });
    const optTd = h('td'); optTd.append(opts);
    const act = h('td'); act.append(send, rm);
    const link = a.web_url || a.itch_page;
    const src = h('td', '', link ? 'Link' : 'Mac');
    if (link) src.title = link;
    tr.append(h('td', '', a.name), h('td', '', a.kind.toUpperCase()), optTd, src, h('td', '', fmtSize(a.size)), act);
    return tr;
  }));
  if (dls.some(d => !d.error) && currentView === 'setup') appsTimer = setTimeout(refreshApps, 1000);
}
$('#appLinkForm').addEventListener('submit', async e => {
  e.preventDefault();
  try {
    await api('/api/apps/add_url', { url: $('#appLink').value.trim(), name: $('#appLinkName').value.trim() });
    $('#appLink').value = ''; $('#appLinkName').value = '';
    refreshApps();
  } catch (err) { if (err.message !== 'auth') toast(err.message, 'err'); }
});
const appDrop = $('#appDrop');
function uploadApp(file) {
  if (!file) return;
  if (!/\.(msi|exe|zip)$/i.test(file.name)) { toast('Choose an MSI, EXE, or ZIP file.', 'err'); return; }
  const xhr = new XMLHttpRequest();
  xhr.open('POST', `/api/apps/upload?name=${encodeURIComponent(file.name)}`);
  xhr.upload.onprogress = e => { if (e.lengthComputable) $('#appBar').style.width = `${(e.loaded / e.total) * 100}%`; };
  xhr.onload = () => {
    $('#appBar').style.width = '0';
    $('#appState').textContent = 'Drop MSI, EXE or ZIP';
    if (xhr.status === 200) {
      const r = JSON.parse(xhr.responseText);
      toast(`${r.app.name} added. Press Send to install it on the computers that are on.`, 'ok');
      refreshApps();
    } else { let m = ''; try { m = JSON.parse(xhr.responseText).error; } catch (e) { m = xhr.statusText; } toast(`Couldn’t add the file: ${m}`, 'err'); }
  };
  xhr.onerror = () => { $('#appState').textContent = 'Drop MSI, EXE or ZIP'; toast('Upload stopped. Check the connection and try again.', 'err'); };
  $('#appState').textContent = `Adding ${file.name}…`;
  xhr.send(file);
}
$('#appFile').addEventListener('change', e => { uploadApp(e.target.files[0]); e.target.value = ''; });
appDrop.addEventListener('dragover', e => { e.preventDefault(); appDrop.classList.add('over'); });
appDrop.addEventListener('dragleave', () => appDrop.classList.remove('over'));
appDrop.addEventListener('drop', e => { e.preventDefault(); appDrop.classList.remove('over'); uploadApp(e.dataTransfer.files[0]); });

$('#logoutBtn').addEventListener('click', async () => { try { await api('/api/logout', {}); } catch (e) { /* ignore */ } showLogin(); });

// ------------------------------------------------------------------ terminal

let termShell = 'ps';
let snippets = [];
function setShell(sh) {
  termShell = sh;
  $$('.seg [data-shell]').forEach(b => b.setAttribute('aria-checked', String(b.dataset.shell === sh)));
}
$$('.seg [data-shell]').forEach(b => b.addEventListener('click', () => setShell(b.dataset.shell)));

// Computer picker (Terminal, Lessons): the same selection as in Room. "All" = whole class.
function renderPick(box) {
  const all = h('button', `chip all${selected.size ? '' : ' sel'}`, 'All');
  all.addEventListener('click', () => { selected.clear(); selectionChanged(); });
  const chips = hosts.slice().sort(byNumber).map(x => {
    const c = h('button', `chip${selected.has(x.name) ? ' sel' : ''}${x.online ? '' : ' off'}`, deskNumber(x.name));
    c.title = `Computer ${deskNumber(x.name)}${x.online ? '' : ' (off)'}`;
    c.addEventListener('click', () => toggleSel(x.name));
    return c;
  });
  box.replaceChildren(all, ...chips);
}
function renderTerm() {
  renderPick($('#termPick'));
  const names = scopeNames();
  const on = onlineIn(names).length;
  $('#termScope').textContent = selected.size ? `${on} of ${names.length} online` : `All · ${on} online`;
  $('#termMac').hidden = !(serverLocal && selected.size === 1);
  renderTermOut();
}
function renderTermOut() {
  const box = $('#termOut');
  const runs = jobsCache.filter(j => j.action === 'exec').slice(0, 15);
  const sig = JSON.stringify(runs) + [...openJobs].join();
  if (box._sig === sig) return;   // unchanged: keep the text selection
  box._sig = sig;
  keepScroll(box, () => box.replaceChildren(...runs.map(jobCard)));
}
async function termRun() {
  const script = $('#termText').value.trim();
  if (!script) { $('#termText').focus(); return; }
  const id = await doAction('exec', onlineIn(scopeNames()), { script, shell: termShell });
  if (!id) return;
  openJobs.add(id);
  await refreshJobs();
}
$('#termRun').addEventListener('click', termRun);
$('#termText').addEventListener('keydown', e => {
  if (e.key === 'Enter' && (e.metaKey || e.ctrlKey)) { e.preventDefault(); termRun(); }
});
$('#termMac').addEventListener('click', () => openMacTerminal([...selected][0]));
async function openMacTerminal(name) {
  try { await api('/api/terminal', { host: name }); } catch (err) { if (err.message !== 'auth') toast(err.message, 'err'); }
}

async function loadSnippets() {
  try { snippets = (await api('/api/snippets')).snippets; } catch (e) { return; }
  renderSnippets();
}
function renderSnippets() {
  $('#snips').replaceChildren(...snippets.map((sn, i) => {
    const c = h('span', 'snip');
    const b = h('button', '', sn.name);
    b.title = sn.script;
    b.addEventListener('click', () => { $('#termText').value = sn.script; setShell(sn.shell); $('#termText').focus(); });
    const x = h('button', 'x', '×');
    x.setAttribute('aria-label', `Delete ${sn.name}`);
    x.addEventListener('click', async () => {
      if (!(await confirmDialog(`Delete “${sn.name}”?`, '', 'Delete', true))) return;
      snippets.splice(i, 1);
      saveSnippets();
    });
    c.append(b, x);
    return c;
  }));
}
async function saveSnippets() {
  try { snippets = (await api('/api/snippets', { snippets })).snippets; } catch (err) { if (err.message !== 'auth') toast(err.message, 'err'); }
  renderSnippets();
}
$('#termSave').addEventListener('click', async () => {
  const script = $('#termText').value.trim();
  if (!script) { $('#termText').focus(); return; }
  const name = await confirmDialog('Save command', '', 'Save', false, script.split('\n')[0].slice(0, 40));
  if (!name) return;
  const at = snippets.findIndex(x => x.name === name);
  const item = { name, shell: termShell, script };
  if (at >= 0) snippets[at] = item; else snippets.push(item);
  saveSnippets();
});

// ------------------------------------------------------------------ lessons
// Lessons live in lessons/<id>/ on the Mac: lesson.json lists the steps, each step runs a script.

let lessons = [];
let lessonFileFor = null;
const renderLessonPick = () => renderPick($('#lessonPick'));
async function loadLessons() {
  try { lessons = (await api('/api/lessons')).lessons; } catch (e) { return; }
  $('#lessonList').replaceChildren(...lessons.map(l => {
    const card = h('div', 'group-box lesson');
    const head = h('div', 'lesson-head');
    head.append(h('h2', '', l.title));
    if (l.subtitle) head.append(h('span', 'secondary', l.subtitle));
    if (l.guide) {
      const g = h('button', 'btn step guide', 'Guide');
      pressable(g, 0.97);
      g.addEventListener('click', () => window.open(`/guide/${encodeURIComponent(l.id)}`, '_blank'));
      head.append(g);
    }
    const steps = h('div', 'steps');
    l.steps.forEach((st, i) => {
      const b = h('button', `btn step${st.destructive ? ' destructive' : ''}`);
      b.append(h('span', 'step-n', String(i + 1)), h('span', '', st.label));
      pressable(b, 0.97);
      b.addEventListener('click', () => runLessonStep(l, i));
      steps.append(b);
    });
    card.append(head, steps);
    return card;
  }));
  renderLessonOut();
}
async function runLessonStep(l, i) {
  const st = l.steps[i];
  if (st.type === 'teacher') return openTeacherPage(l);
  const names = onlineIn(scopeNames());
  if (!names.length) { toast('None of these computers are online.', 'err'); return; }
  if (st.type === 'file') { lessonFileFor = l; $('#lessonFile').click(); return; }
  if (st.confirm) {
    const label = st.label.replace('…', '');
    const count = names.length === 1 ? `Computer ${deskNumber(names[0])}` : `${names.length} computers`;
    if (!(await confirmDialog(`${label}?`, `${count}. ${st.confirm}`, label, !!st.destructive))) return;
  }
  const id = await doAction('lesson', names, { lesson: l.id, step: i, title: l.title, label: st.label });
  if (id) { openJobs.add(id); refreshJobs(); }
}
// Teacher page of a lesson helper on the Mac (class mail): the panel starts the helper if needed.
// The tab opens before the request, so Safari does not block it as a pop-up.
async function openTeacherPage(l) {
  const w = window.open('about:blank', '_blank');
  let r;
  try { r = await api(`/api/service?lesson=${encodeURIComponent(l.id)}`); } catch (e) { r = { error: 'The panel did not answer.' }; }
  if (r.error || !r.url) { if (w) w.close(); toast(r.error || 'No teacher page.', 'err'); return; }
  if (w) w.location = r.url; else window.open(r.url, '_blank');
}
$('#lessonFile').addEventListener('change', e => {
  const file = e.target.files[0];
  e.target.value = '';
  if (!file) return;
  const xhr = new XMLHttpRequest();
  xhr.open('POST', `/api/share/upload?name=${encodeURIComponent(file.name)}`);
  xhr.onload = async () => {
    if (xhr.status !== 200) { toast('Upload failed.', 'err'); return; }
    const r = JSON.parse(xhr.responseText);
    const id = await doAction('send_file', onlineIn(scopeNames()), { src: r.src, name: r.name, lesson: lessonFileFor ? lessonFileFor.id : '' });
    if (id) { openJobs.add(id); refreshJobs(); }
  };
  xhr.onerror = () => toast('Upload stopped.', 'err');
  toast(`Uploading ${file.name}…`);
  xhr.send(file);
});
function renderLessonOut() {
  const box = $('#lessonOut');
  const runs = jobsCache.filter(j => j.action === 'lesson' || (j.action === 'send_file' && j.args.lesson)).slice(0, 15);
  const sig = JSON.stringify(runs) + [...openJobs].join();
  if (box._sig === sig) return;
  box._sig = sig;
  keepScroll(box, () => box.replaceChildren(...runs.map(jobCard)));
}

// ------------------------------------------------------------------ keyboard

window.addEventListener('keydown', e => {
  if (e.key === 'Escape') {
    if (dialogResolve) return closeDialog(false);
    if (!zoom.hidden) return zoomClose();
    if (!formPane.hidden) return showPane('actions');
    if (selected.size) { selected.clear(); selectionChanged(); }
    return;
  }
  if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'a' && currentView === 'room' && !typing()) {
    e.preventDefault();
    selectAll();
  }
});

// ------------------------------------------------------------------ polling

let pollTimer = 0;
async function poll() {
  clearTimeout(pollTimer);
  try {
    const s = await api('/api/state');
    hosts = s.hosts;
    serverLocal = !!s.local;
    renderRoom();
    if (currentView === 'terminal') renderTerm();
    if (currentView === 'lessons') renderLessonPick();
    renderInspector(false);
    renderToolbar();
    if (s.running) watchJobs();
    pollTimer = setTimeout(poll, 3000);
  } catch (e) {
    if (e.message !== 'auth') pollTimer = setTimeout(poll, 5000);
  }
}

function start() {
  $('#app').hidden = false;
  poll().then(() => { const v = location.hash.slice(1); if (TITLES[v]) showView(v); });
  refreshJobs();
  journalBoot();
}

api('/api/state').then(() => start()).catch(() => {});
