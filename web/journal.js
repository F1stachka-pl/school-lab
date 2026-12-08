// Journal: lesson sign-in, attendance and grades (server: journal.py).
let journal = null;        // last /api/journal answer
let journalView = null;    // id of a past lesson open in the table, or null for the running one
let journalTimer = 0;
let journalLessons = [];
let journalEditing = null; // class being edited, '' for a new one

const fmtTime = t => new Date(t * 1000).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
const fmtDay = t => new Date(t * 1000).toLocaleDateString([], { day: '2-digit', month: '2-digit', year: 'numeric' });
const classSort = (a, b) => parseFloat(a) - parseFloat(b) || a.localeCompare(b);

async function journalOpen() {
  try { journalLessons = (await api('/api/lessons')).lessons; } catch (e) { }
  await journalLoad();
  journalWatch();
}
function journalWatch() {
  clearTimeout(journalTimer);
  journalTimer = setTimeout(async () => {
    if (currentView === 'journal' || (journal && journal.active)) await journalLoad(true);
    journalWatch();
  }, currentView === 'journal' ? 3000 : 10000);
}
async function journalLoad(quiet) {
  try {
    journal = await api('/api/journal' + (journalView ? `?id=${encodeURIComponent(journalView)}` : ''));
  } catch (e) { if (!quiet && e.message !== 'auth') toast(e.message, 'err'); return; }
  journalRender(quiet);
}
async function journalPost(what, body) {
  try {
    journal = Object.assign(journal || {}, await api(`/api/journal/${what}`, body || {}));
    if (journalView) await journalLoad(true); else journalRender();
    return true;
  } catch (e) { if (e.message !== 'auth') toast(e.message, 'err'); return false; }
}

function journalRender(quiet) {
  if (!journal) return;
  const a = journal.active;
  const badge = $('#journalBadge');
  badge.hidden = !a;
  if (a) badge.textContent = `${a.present}/${a.total}`;
  if (currentView !== 'journal') return;
  $('#jStart').hidden = !!a;
  if (!quiet || !document.activeElement || !document.activeElement.closest('#jStart')) renderStartForm();
  const s = journalView ? journal.session : a;
  $('#jSession').hidden = !s;
  if (s) renderSession(s);
  renderHistory();
  if (!quiet) { renderClasses(); renderProfiles(); }
}

function renderStartForm() {
  const cls = Object.keys(journal.classes).sort(classSort);
  const sel = $('#jClass');
  const keep = sel.value;
  sel.replaceChildren(...cls.map(c => { const o = h('option', '', c); o.value = c; return o; }));
  if (cls.includes(keep)) sel.value = keep;
  const ls = $('#jLesson');
  const keepL = ls.value;
  const none = h('option', '', 'No lesson: attendance only');
  none.value = '';
  ls.replaceChildren(none, ...journalLessons.map(l => {
    const o = h('option', '', l.subtitle ? `${l.title} · ${l.subtitle}` : l.title);
    o.value = l.id;
    return o;
  }));
  ls.value = journalLessons.some(l => l.id === keepL) ? keepL : '';
}
$('#jStartBtn').addEventListener('click', async () => {
  const klasa = $('#jClass').value;
  if (!klasa) { toast('Add a class first.', 'err'); return; }
  if (await journalPost('start', { klasa, lesson: $('#jLesson').value })) {
    journalView = null;
    toast(`Lesson started: class ${klasa}.`, 'ok');
  }
});
$('#jEnd').addEventListener('click', async () => {
  const a = journal && journal.active;
  if (!a) return;
  const missing = a.rows.filter(r => r.present && r.pl == null).length;
  const text = (a.has_check ? 'Every signed-in computer is checked one last time. ' : '') +
    (missing && !a.has_check ? `${missing} present student(s) have no grade yet. ` : '') +
    'The sign-in windows close.';
  if (!(await confirmDialog(`End the lesson for class ${a.klasa}?`, text, 'End Lesson', true))) return;
  const id = a.id;
  if (await journalPost('end')) {
    journalView = id;
    await journalLoad(true);
    toast('Lesson ended. The last results come in during the next minute.', 'ok');
  }
});
$('#jCheck').addEventListener('click', async () => {
  if (await journalPost('check')) toast('Checking every signed-in computer…');
});
$('#jBack').addEventListener('click', () => { journalView = null; journalLoad(); });

function flagEl(text) {
  const warn = /^(same work|jump|tried|no result|late)/.test(text);
  return h('span', `flag${warn ? ' warn' : ''}`, text);
}
function renderSession(s) {
  $('#jTitle').textContent = `Class ${s.klasa}` + (s.lesson_title ? ` · ${s.lesson_title}` : '');
  const prof = (journal.config.profiles[s.profile] || {}).label || s.profile;
  const mins = Math.round(((s.end || Date.now() / 1000) - s.start) / 60);
  $('#jSub').textContent = `${fmtDay(s.start)} ${fmtTime(s.start)}${s.end ? `–${fmtTime(s.end)}` : ` · ${mins} min`} · ` +
    `present ${s.present} of ${s.total} · ${prof} grading`;
  $('#jCheck').hidden = !s.active || !s.has_check;
  $('#jEnd').hidden = !s.active;
  $('#jBack').hidden = s.active;
  $('#jCsv').href = `/api/journal/csv?id=${encodeURIComponent(s.id)}`;
  $('#jCsv').setAttribute('download', `dziennik-${s.klasa}-${fmtDay(s.start).replace(/\D/g, '')}.csv`);
  const rows = s.rows.map(r => {
    const tr = h('tr', r.present ? '' : 'absent');
    tr.append(h('td', '', String(r.nr)), h('td', '', r.name + (r.in_list ? '' : ' (not on list)')),
      h('td', '', r.pc ? deskNumber(r.pc) : (r.present ? '—' : '')),
      h('td', '', r.present ? fmtTime(r.at) : 'absent'));
    const res = h('td');
    if (r.pts != null) {
      res.append(h('div', '', `${r.pts}/${r.max} · ${r.pct}%`));
      const detail = h('div', 'result', r.result.replace(/^.*?\|\s*/, ''));
      if (r.result.includes('brak') || r.result.includes('uwaga')) res.append(detail);
    }
    tr.append(res, h('td', `grade${r.pl_set ? ' set' : ''}`, r.pl != null ? String(r.pl) : ''),
      h('td', `grade${r.ua_set ? ' set' : ''}`, r.ua != null ? String(r.ua) : ''));
    const notes = h('td');
    const fl = h('div', 'flags');
    r.flags.forEach(f => fl.append(flagEl(f)));
    if (r.note) fl.append(h('span', 'flag', r.note));
    notes.append(fl);
    const act = h('td');
    if (r.present) {
      const g = h('button', 'btn plain small', 'Grade…');
      g.addEventListener('click', () => editGrade(s, r));
      act.append(g);
      if (s.active && r.pc) {
        const out = h('button', 'btn plain small', 'Sign Out');
        out.title = 'The sign-in window opens again on this computer';
        out.addEventListener('click', async () => {
          if (await confirmDialog(`Sign out computer ${deskNumber(r.pc)}?`, 'The sign-in window opens there again.', 'Sign Out', false))
            journalPost('assign', { id: s.id, name: '', pc: r.pc });
        });
        act.append(out);
      }
    } else {
      const p = h('button', 'btn plain small', 'Mark Present');
      p.addEventListener('click', () => journalPost('assign', { id: s.id, name: r.name, pc: '' }));
      act.append(p);
    }
    tr.append(notes, act);
    return tr;
  });
  keepScroll($('#jRows'), () => $('#jRows').replaceChildren(...rows));
}
async function editGrade(s, r) {
  const cur = [r.pl_set ? r.pl : '', r.ua_set ? r.ua : ''].join(' ').trim();
  const v = await confirmDialog(`Grade for ${r.name}`,
    `Type the 1–6 grade, then the 1–12 grade, then a note if needed, for example: 5 10 good work. ` +
    `Leave it empty to go back to the automatic grade (${r.pl != null && !r.pl_set ? `${r.pl} and ${r.ua}` : 'none yet'}).`,
    'Save', false, cur);
  if (v === false) return;
  const m = String(v).match(/^\s*(\d+)?\s*(\d+)?\s*(.*)$/);
  journalPost('grade', { id: s.id, name: r.name, pl: m[1] || '', ua: m[2] || '', note: m[3] || '' });
}

function renderHistory() {
  const rows = (journal.history || []).filter(x => x.end).slice(0, 40).map(x => {
    const tr = h('tr');
    tr.append(h('td', '', `${fmtDay(x.start)} ${fmtTime(x.start)}`), h('td', '', x.klasa), h('td', '', x.lesson_title || '—'),
      h('td', '', String(x.present)));
    const act = h('td');
    const open = h('button', 'btn plain small', 'Open');
    open.addEventListener('click', () => { journalView = x.id; journalLoad(); });
    const csv = h('a', 'btn plain small', 'CSV');
    csv.href = `/api/journal/csv?id=${encodeURIComponent(x.id)}`;
    csv.setAttribute('download', `dziennik-${x.klasa}-${fmtDay(x.start).replace(/\D/g, '')}.csv`);
    const del = h('button', 'btn plain small', 'Delete…');
    del.addEventListener('click', async () => {
      if (!(await confirmDialog('Delete this lesson?', `Class ${x.klasa}, ${fmtDay(x.start)}. Its attendance and grades are removed for good.`, 'Delete', true))) return;
      if (journalView === x.id) journalView = null;
      journalPost('delete', { id: x.id });
    });
    act.append(open, csv, del);
    tr.append(act);
    return tr;
  });
  if (!rows.length) { const tr = h('tr'); const td = h('td', 'secondary', 'No lessons yet.'); td.colSpan = 5; tr.append(td); rows.push(tr); }
  keepScroll($('#jHist'), () => $('#jHist').replaceChildren(...rows));
}

function renderClasses() {
  const cls = Object.keys(journal.classes).sort(classSort);
  $('#jClasses').replaceChildren(...cls.map(c => {
    const b = h('button', 'btn', `${c} · ${journal.classes[c].length}`);
    b.addEventListener('click', () => openClassEdit(c));
    return b;
  }));
}
function openClassEdit(c) {
  journalEditing = c;
  $('#jEdit').hidden = false;
  $('#jEditName').value = c;
  $('#jEditName').disabled = !!c;
  $('#jEditText').value = c ? journal.classes[c].join('\n') : '';
  ($('#jEditName').disabled ? $('#jEditText') : $('#jEditName')).focus();
}
$('#jAddClass').addEventListener('click', () => openClassEdit(''));
$('#jEditCancel').addEventListener('click', () => { $('#jEdit').hidden = true; });
$('#jEditSave').addEventListener('click', async () => {
  const klasa = $('#jEditName').value.trim();
  const text = $('#jEditText').value;
  if (!text.trim() && !(await confirmDialog(`Remove class ${klasa}?`, 'The list is empty. Past lessons stay.', 'Remove', true))) return;
  if (await journalPost('class', { klasa, text })) { $('#jEdit').hidden = true; renderClasses(); renderStartForm(); }
});

function renderProfiles() {
  const cfg = journal.config;
  const box = $('#jProfiles');
  box.replaceChildren(...Object.entries(cfg.profiles).map(([pid, p]) => {
    const card = h('div', 'j-profile');
    card.dataset.pid = pid;
    card.append(h('h3', '', p.label || pid));
    const grid = h('div', 'j-grid');
    const thr = Object.fromEntries(p.pl.map(([t, g]) => [g, t]));
    [6, 5, 4, 3, 2].forEach(g => {
      const inp = h('input');
      inp.type = 'number'; inp.min = 0; inp.max = 100; inp.dataset.g = g;
      inp.value = thr[g] != null ? thr[g] : '';
      grid.append(h('span', '', `Grade ${g} from %`), inp);
    });
    const ua = h('select');
    ua.dataset.k = 'ua';
    [['round', 'rounded'], ['floor', 'never rounded up']].forEach(([v, t]) => { const o = h('option', '', t); o.value = v; ua.append(o); });
    ua.value = p.ua;
    const auto = h('input'); auto.type = 'number'; auto.min = 0; auto.max = 45; auto.dataset.k = 'auto_check'; auto.value = p.auto_check;
    const late = h('input'); late.type = 'number'; late.min = 0; late.max = 45; late.dataset.k = 'late'; late.value = p.late;
    grid.append(h('span', '', '1–12 grade'), ua, h('span', '', 'Automatic check every … min (0 = off)'), auto,
      h('span', '', 'Late after … min'), late);
    card.append(grid);
    return card;
  }), (() => {
    const card = h('div', 'j-profile');
    card.append(h('h3', '', 'Grading by class'));
    const map = h('div', 'j-classmap');
    ['5', '6', '7', '8', '9', '10', '11'].forEach(g => {
      const sel = h('select');
      sel.dataset.grade = g;
      Object.entries(cfg.profiles).forEach(([pid, p]) => { const o = h('option', '', p.label || pid); o.value = pid; sel.append(o); });
      sel.value = cfg.grades[g] || 'simple';
      const l = h('label', '', `${g}`);
      l.append(sel);
      map.append(l);
    });
    card.append(map, h('p', 'secondary small', 'Below the lowest threshold the grade is 1. The 1–12 grade is the percentage of 12 points.'));
    return card;
  })());
}
$('#jCfgSave').addEventListener('click', async () => {
  const profiles = {};
  $$('#jProfiles .j-profile[data-pid]').forEach(card => {
    const p = { pl: [] };
    card.querySelectorAll('input[data-g]').forEach(i => { if (i.value !== '') p.pl.push([Number(i.value), Number(i.dataset.g)]); });
    card.querySelectorAll('[data-k]').forEach(i => { p[i.dataset.k] = i.dataset.k === 'ua' ? i.value : Number(i.value); });
    profiles[card.dataset.pid] = p;
  });
  const grades = {};
  $$('#jProfiles select[data-grade]').forEach(s => { grades[s.dataset.grade] = s.value; });
  if (await journalPost('config', { profiles, grades })) { renderProfiles(); toast('Grading saved.', 'ok'); }
});

// Called by app.js start(): the badge in the sidebar shows attendance while a lesson runs.
function journalBoot() {
  api('/api/journal').then(r => { journal = r; journalRender(true); journalWatch(); }).catch(() => {});
}
