#!/usr/bin/env python3
"""Classroom mail ("Poczta klasowa") for the e-mail lesson: works without internet,
Google accounts or phones. Runs on the teacher's Mac next to the panel.

Students open http://<Mac>:8770, type their first name and get imie@klasa.lab.
They can write, reply, forward, use To / DW (CC) / UDW (BCC), keep contacts and
groups (a group name in "Do" sends to every member) and report phishing.
The teacher page (/nauczyciel?k=<key>, printed at start) sends the lesson mails
and shows each student's progress on 6 tasks.

State: data/poczta.json (data/ is never in the repository).
"""
import html
import json
import os
import re
import secrets
import threading
import time
import unicodedata
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT = 8770
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
DATA = os.path.join(ROOT, "data", "poczta.json")
PDF = os.path.join(HERE, "plan wycieczki.pdf")
DOMAIN = "klasa.lab"
TEACHER = "nauczyciel@" + DOMAIN
PHISH = "bezpieczenstwo@k1asa.lab"      # "k1asa" with a digit one: a lookalike domain
lock = threading.Lock()


def load():
    try:
        with open(DATA, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return {"key": secrets.token_hex(4), "users": {}, "sessions": {}, "msgs": [], "clicks": [], "lesson": {}}


db = load()


def save():
    tmp = DATA + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(db, f, ensure_ascii=False)
    os.replace(tmp, DATA)


def slug(name):
    s = unicodedata.normalize("NFKD", name.strip().lower().replace("ł", "l"))
    s = re.sub(r"[^a-z0-9]+", ".", s.encode("ascii", "ignore").decode()).strip(".")
    return s[:20] or "uczen"


def user(addr):
    return db["users"].get(addr)


def new_user(name):
    base = slug(name)
    addr, n = base + "@" + DOMAIN, 1
    while addr in db["users"]:
        n += 1
        addr = "%s%d@%s" % (base, n, DOMAIN)
    db["users"][addr] = {"name": name.strip()[:40], "contacts": [], "groups": {}, "spam": [], "reported": [], "read": []}
    return addr


def expand(field, u):
    """Addresses from a To/DW/UDW field. A group name becomes its members."""
    out = []
    for part in re.split(r"[,;\s]+", field or ""):
        p = part.strip().lower()
        if not p:
            continue
        g = next((m for k, m in u["groups"].items() if k.lower() == p), None) if u else None
        for a in (g if g is not None else [p]):
            if a not in out:
                out.append(a)
    return out


def send(frm, to, cc, bcc, subject, body, attach=None, reply=None, fwd=None, group=None):
    m = {"id": secrets.token_hex(5), "from": frm, "to": to, "cc": cc, "bcc": bcc, "subject": subject[:200],
         "body": body[:5000], "time": time.time(), "attach": attach or [], "reply": reply, "fwd": fwd, "group": group}
    db["msgs"].append(m)
    return m


def name_of(addr):
    if addr == TEACHER:
        return "Nauczyciel"
    if addr == PHISH:
        return "Bezpieczeństwo konta"
    u = user(addr)
    return u["name"] if u else addr


def visible(m, me):
    """What this user may see of a message: UDW only for the sender (and the teacher page)."""
    v = dict(m)
    if m["from"] != me:
        v["bcc"] = [me] if me in m["bcc"] else []
    return v


def tasks(addr):
    """6 tasks, True/False each. The lesson mails are in db['lesson']."""
    u = user(addr)
    les = db["lesson"]
    sent = [m for m in db["msgs"] if m["from"] == addr]
    t = {}
    t["1. Odpowiedź na Zadanie 1"] = any(m["reply"] == les.get("zadanie") and TEACHER in m["to"] + m["cc"] + m["bcc"] for m in sent)
    t["2. 3 kontakty w książce adresowej"] = len(u["contacts"]) >= 3
    t["3. Grupa (min. 3 osoby), wiadomość do grupy, nauczyciel w UDW"] = any(
        m["group"] and len(m["to"]) >= 3 and TEACHER in m["bcc"] for m in sent)
    t["4. Przekazany plan wycieczki z załącznikiem, nauczyciel w DW"] = any(
        m["fwd"] == les.get("plan") and m["attach"] and TEACHER in m["cc"] for m in sent)
    clicked = any(c["user"] == addr for c in db["clicks"])
    t["5. Phishing zgłoszony" + (" (ale KLIKNIĘTY link!)" if clicked else "")] = les.get("phish") in u["reported"] and not clicked
    t["6. Każda wysłana wiadomość ma temat"] = bool(sent) and all(m["subject"].strip() for m in sent)
    return t


PLAN_TEXT = """Dzień dobry,

w załączniku jest plan naszej wycieczki do Torunia.
Zadanie: przekaż tę wiadomość (przycisk „Przekaż”) koledze lub koleżance.
Mnie dodaj w polu DW.

Pozdrawiam
Nauczyciel"""
ZAD_TEXT = """Cześć!

Odpowiedz na tę wiadomość przyciskiem „Odpowiedz” (nie pisz nowej).
Napisz: jak masz na imię i jaki jest Twój ulubiony przedmiot?
Pamiętaj o powitaniu na początku i podpisie na końcu.

Pozdrawiam
Nauczyciel"""
PHISH_TEXT = """Szanowny Użytkowniku,

wykryliśmy podejrzane logowanie na Twoje konto.
Jeśli nie potwierdzisz hasła w ciągu 24 godzin, konto zostanie ZABLOKOWANE NA ZAWSZE.

Kliknij tutaj, aby potwierdzić hasło: [[LINK]]

Zespół Bezpieczeństwa"""


def lesson_mails():
    """Sends the three lesson mails to every student (BCC), once per student."""
    studs = [a for a in db["users"]]
    have = set(db["lesson"].get("got", []))
    new = [a for a in studs if a not in have]
    if not new:
        return 0
    z = send(TEACHER, [TEACHER], [], new, "Zadanie 1", ZAD_TEXT)
    p = send(TEACHER, [TEACHER], [], new, "Plan wycieczki do Torunia", PLAN_TEXT, ["plan wycieczki.pdf"])
    f = send(PHISH, [], [], new, "PILNE!!! Twoje konto zostanie zablokowane w ciągu 24h", PHISH_TEXT)
    # All students share the same three mails: the first send defines the ids, later ones reuse them.
    for key, m in (("zadanie", z), ("plan", p), ("phish", f)):
        if key in db["lesson"]:
            old = next(x for x in db["msgs"] if x["id"] == db["lesson"][key])
            old["bcc"] += new
            db["msgs"].remove(m)
        else:
            db["lesson"][key] = m["id"]
    db["lesson"]["got"] = sorted(have | set(new))
    return len(new)


# ------------------------------------------------------------------ HTTP

class H(BaseHTTPRequestHandler):
    def log_message(self, fmt, *a):
        # Only logins, sends and errors, with the PC address: enough to find a stuck student.
        if self.command == "POST" or (a and str(a[1]) not in ("200", "304")):
            print("%s %s %s %s" % (time.strftime("%H:%M:%S"), self.client_address[0], self.command, self.path), flush=True)

    def send_body(self, body, ctype="text/html; charset=utf-8", code=200, headers=None):
        b = body.encode() if isinstance(body, str) else body
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(b)))
        self.send_header("Cache-Control", "no-store")
        for k, v in (headers or {}).items():
            self.send_header(k, v)
        self.end_headers()
        self.wfile.write(b)

    def me(self):
        c = self.headers.get("Cookie", "")
        m = re.search(r"pk=([0-9a-f]+)", c)
        return db["sessions"].get(m.group(1)) if m else None

    def body_json(self):
        n = int(self.headers.get("Content-Length") or 0)
        return json.loads(self.rfile.read(n) or b"{}") if 0 < n < 100000 else {}

    def do_GET(self):
        u = urllib.parse.urlsplit(self.path)
        q = urllib.parse.parse_qs(u.query)
        if u.path == "/":
            return self.send_body(PAGE)
        if u.path == "/plik":
            if not self.me():
                return self.send_body("", code=403)
            with open(PDF, "rb") as f:
                return self.send_body(f.read(), "application/pdf")
        if u.path == "/weryfikacja":          # the phishing link
            me = self.me()
            if me:
                with lock:
                    db["clicks"].append({"user": me, "time": time.time()})
                    save()
            return self.send_body(CAUGHT)
        if u.path == "/nauczyciel":
            if q.get("k", [""])[0] != db["key"]:
                return self.send_body("Brak dostępu", code=403)
            return self.send_body(teacher_page())
        if u.path == "/api/box":
            me = self.me()
            if not me or not user(me):
                return self.send_body(json.dumps({"login": True}), "application/json")
            with lock:
                uu = user(me)
                msgs = [visible(m, me) for m in db["msgs"] if me == m["from"] or me in m["to"] + m["cc"] + m["bcc"]]
                names = {a: name_of(a) for m in msgs for a in [m["from"]] + m["to"] + m["cc"] + m["bcc"]}
                return self.send_body(json.dumps({"me": me, "name": uu["name"], "msgs": msgs, "names": names,
                                                  "contacts": uu["contacts"], "groups": uu["groups"],
                                                  "spam": uu["spam"], "read": uu["read"],
                                                  "everyone": sorted(db["users"]) + [TEACHER]}, ensure_ascii=False),
                                      "application/json")
        return self.send_body("Nie ma", code=404)

    def do_POST(self):
        u = urllib.parse.urlsplit(self.path)
        try:
            b = self.body_json()
        except ValueError:
            return self.send_body("{}", "application/json", 400)
        with lock:
            if u.path == "/api/login":
                name = str(b.get("name", "")).strip()
                if len(name) < 2:
                    return self.send_body(json.dumps({"error": "Wpisz swoje imię"}), "application/json")
                addr = new_user(name)
                tok = secrets.token_hex(12)
                db["sessions"][tok] = addr
                save()
                return self.send_body(json.dumps({"ok": addr}), "application/json",
                                      headers={"Set-Cookie": "pk=%s; Path=/; Max-Age=86400" % tok})
            if u.path == "/api/teacher":
                if b.get("k") != db["key"]:
                    return self.send_body("{}", "application/json", 403)
                if b.get("act") == "mails":
                    n = lesson_mails()
                elif b.get("act") == "reset":
                    db.update({"users": {}, "sessions": {}, "msgs": [], "clicks": [], "lesson": {}})
                    n = 0
                save()
                return self.send_body(json.dumps({"ok": n}), "application/json")
            me = self.me()
            uu = user(me) if me else None
            if not uu:
                return self.send_body(json.dumps({"error": "Zaloguj się ponownie"}), "application/json")
            err = None
            if u.path == "/api/send":
                to, cc, bcc = (expand(b.get(k), uu) for k in ("to", "cc", "bcc"))
                known = set(db["users"]) | {TEACHER}
                bad = [a for a in to + cc + bcc if a not in known]
                if bad:
                    err = "Nie ma takiego adresu: " + ", ".join(bad)
                elif not to + cc + bcc:
                    err = "Wpisz odbiorcę w polu Do"
                else:
                    grp = next((k for k in uu["groups"] if k.lower() in re.split(r"[,;\s]+", str(b.get("to", "")).lower())), None)
                    att = []
                    src = next((m for m in db["msgs"] if m["id"] == b.get("fwd")), None)
                    if src and (me == src["from"] or me in src["to"] + src["cc"] + src["bcc"]):
                        att = src["attach"]
                    send(me, to, cc, bcc, str(b.get("subject", "")), str(b.get("body", "")), att,
                         b.get("reply"), b.get("fwd") if src else None, grp)
            elif u.path == "/api/contact":
                a = str(b.get("addr", "")).strip().lower()
                if a not in db["users"] and a != TEACHER:
                    err = "Nie ma takiego adresu: " + a
                elif a not in uu["contacts"]:
                    uu["contacts"].append(a)
            elif u.path == "/api/group":
                g = str(b.get("name", "")).strip()[:30]
                mem = [a for a in b.get("members", []) if a in uu["contacts"]]
                if not re.match(r"^[\w\-]+$", g):
                    err = "Nazwa grupy: jedno słowo bez spacji, np. Projekt7A"
                elif not mem:
                    err = "Zaznacz osoby z kontaktów"
                else:
                    uu["groups"][g] = mem
            elif u.path == "/api/flag":
                mid = str(b.get("id", ""))
                if b.get("act") == "spam":
                    if mid not in uu["spam"]:
                        uu["spam"].append(mid)
                    if b.get("phishing") and mid not in uu["reported"]:
                        uu["reported"].append(mid)
                elif b.get("act") == "read" and mid not in uu["read"]:
                    uu["read"].append(mid)
            save()
            return self.send_body(json.dumps({"error": err} if err else {"ok": 1}), "application/json")


def teacher_page():
    rows = []
    for a, u in sorted(db["users"].items(), key=lambda x: x[1]["name"].lower()):
        t = tasks(a)
        done = sum(t.values())
        cells = "".join('<td class="%s" title="%s">%s</td>' % ("ok" if v else "no", html.escape(k), "✔" if v else "·") for k, v in t.items())
        rows.append("<tr><td><b>%s</b><br><small>%s</small></td>%s<td><b>%d/6</b></td></tr>" % (html.escape(u["name"]), a, cells, done))
    heads = "".join("<th>%d</th>" % i for i in range(1, 7))
    names = ["Odpowiedź na Zadanie 1", "3 kontakty", "Grupa + nauczyciel w UDW", "Przekazany plan + nauczyciel w DW",
             "Phishing zgłoszony, link nie kliknięty", "Każda wiadomość ma temat"]
    legend = "".join("<li>%s</li>" % n for n in names)
    clicks = sorted({c["user"] for c in db["clicks"]})
    return TEACHER_PAGE % {"key": db["key"], "heads": heads, "rows": "".join(rows) or '<tr><td colspan="8">Nikt się jeszcze nie zalogował.</td></tr>',
                           "n": len(db["users"]), "legend": legend,
                           "clicks": ", ".join(html.escape(name_of(c)) for c in clicks) or "nikt"}


TEACHER_PAGE = """<!doctype html><html lang="pl"><head><meta charset="utf-8"><title>Poczta klasowa: nauczyciel</title>
<meta http-equiv="refresh" content="10"><style>
body{font:15px Arial,sans-serif;margin:20px;color:#222}table{border-collapse:collapse}td,th{border:1px solid #ccc;padding:5px 9px;text-align:center}
td:first-child{text-align:left}.ok{background:#c8e6c9}.no{background:#fafafa;color:#bbb}button{font:inherit;padding:7px 14px;margin-right:8px}
</style></head><body><h2>Poczta klasowa: nauczyciel</h2>
<p>Uczniów: %(n)s. Strona odświeża się co 10 s.</p>
<p><button onclick="act('mails')">Wyślij maile z lekcji (Zadanie 1, plan wycieczki, phishing) nowym uczniom</button>
<button onclick="if(confirm('Usunąć wszystkich uczniów i wiadomości?'))act('reset')">Wyczyść wszystko (nowa klasa)</button></p>
<table><tr><th>Uczeń</th>%(heads)s<th>Razem</th></tr>%(rows)s</table>
<ol>%(legend)s</ol><p>Kliknęli link w phishingu: <b>%(clicks)s</b></p>
<script>function act(a){fetch('/api/teacher',{method:'POST',body:JSON.stringify({k:'%(key)s',act:a})}).then(r=>r.json()).then(j=>{alert(a=='mails'?'Wysłano do '+j.ok+' uczniów':'Wyczyszczone');location.reload()})}</script>
</body></html>"""

CAUGHT = """<!doctype html><html lang="pl"><head><meta charset="utf-8"><title>Uwaga!</title><style>
body{font:22px Arial,sans-serif;text-align:center;margin-top:12vh;background:#ffebee;color:#b71c1c}</style></head><body>
<h1>To był phishing!</h1><p>Kliknąłeś link w podejrzanej wiadomości.<br>W prawdziwym życiu ktoś mógłby teraz ukraść Twoje hasło.</p>
<p>Wróć do poczty i zgłoś tę wiadomość jako phishing.</p><p><a href="/">Wróć do poczty</a></p></body></html>"""

PAGE = r"""<!doctype html><html lang="pl"><head><meta charset="utf-8"><title>Poczta klasowa</title><style>
*{box-sizing:border-box}body{margin:0;font:15px Arial,sans-serif;color:#202124;background:#f6f8fc}
header{display:flex;align-items:center;gap:16px;padding:10px 18px;background:#fff;border-bottom:1px solid #ddd}
header h1{font-size:20px;margin:0;color:#c5221f}header .me{margin-left:auto;color:#555}
main{display:flex;height:calc(100vh - 52px)}nav{width:200px;padding:12px}nav button{display:block;width:100%;text-align:left;border:0;background:none;padding:9px 14px;border-radius:0 18px 18px 0;font:inherit;cursor:pointer}
nav button.on{background:#d3e3fd;font-weight:bold}nav .new{background:#c2e7ff;border-radius:14px;padding:14px;margin-bottom:12px;font-weight:bold;text-align:center}
#list{width:380px;overflow:auto;background:#fff;border-right:1px solid #eee}#list div.m{padding:10px 14px;border-bottom:1px solid #eee;cursor:pointer}
#list div.m:hover{background:#f2f6fc}#list div.unread{font-weight:bold}#list small{color:#666;display:block;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
#view{flex:1;overflow:auto;padding:20px 28px;background:#fff}#view h2{margin-top:0}.hdr{color:#555;margin-bottom:14px;line-height:1.6}.body{white-space:pre-wrap;line-height:1.5}
.btns button,.form button{font:inherit;padding:7px 16px;margin:12px 8px 0 0;border-radius:16px;border:1px solid #bbb;background:#fff;cursor:pointer}
.btns .warn{border-color:#c5221f;color:#c5221f}.att{display:inline-block;margin-top:14px;padding:8px 12px;border:1px solid #ccc;border-radius:8px;background:#fafafa}
.form label{display:block;margin-top:10px;color:#555}.form input,.form textarea,.form select{width:100%;font:inherit;padding:7px;border:1px solid #ccc;border-radius:6px}
.form textarea{height:200px}.err{color:#c5221f;margin-top:10px}.hint{color:#777;font-size:13px}.cnt li{margin:4px 0}
#login{max-width:420px;margin:12vh auto;background:#fff;padding:30px;border-radius:12px;box-shadow:0 2px 10px #0002}
</style></head><body>
<div id="login" hidden><h2>Poczta klasowa</h2><p>Wpisz swoje imię. Dostaniesz adres e-mail w tej klasie.</p>
<div class="form"><input id="nm" placeholder="Imię"><button onclick="login()">Zaloguj</button><div class="err" id="lerr"></div></div></div>
<div id="app" hidden><header><h1>✉ Poczta klasowa</h1><span class="me" id="meinfo"></span></header>
<main><nav><button class="new" onclick="compose()">✏ Napisz</button>
<button data-f="in" onclick="folder('in')">📥 Odebrane</button><button data-f="sent" onclick="folder('sent')">📤 Wysłane</button>
<button data-f="spam" onclick="folder('spam')">⚠ Spam</button><button data-f="cnt" onclick="contacts()">👤 Kontakty i grupy</button></nav>
<div id="list"></div><div id="view"></div></main></div>
<script>
let D=null,F='in',cur=null;
const $=s=>document.querySelector(s), esc=s=>String(s).replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
async function api(p,b){const r=await fetch(p,b?{method:'POST',body:JSON.stringify(b)}:{});return r.json()}
async function load(){D=await api('/api/box');if(D.login){$('#login').hidden=false;$('#app').hidden=true;return}
 $('#login').hidden=true;$('#app').hidden=false;$('#meinfo').textContent=D.name+' · '+D.me;render()}
async function login(){const j=await api('/api/login',{name:$('#nm').value});if(j.error){$('#lerr').textContent=j.error;return}load()}
const nm=a=>(D.names[a]||a), who=l=>l.map(a=>esc(nm(a))+' &lt;'+esc(a)+'&gt;').join(', ');
function msgs(){const s=new Set(D.spam);let m=D.msgs.slice().sort((a,b)=>b.time-a.time);
 if(F=='sent')return m.filter(x=>x.from==D.me);
 m=m.filter(x=>x.from!=D.me||x.to.concat(x.cc,x.bcc).includes(D.me));return F=='spam'?m.filter(x=>s.has(x.id)):m.filter(x=>!s.has(x.id))}
function folder(f){F=f;cur=null;render()}
function render(){document.querySelectorAll('nav button[data-f]').forEach(b=>b.classList.toggle('on',b.dataset.f==F));if(F=='cnt')return contacts();
 const L=msgs();$('#list').innerHTML=L.map(m=>`<div class="m ${D.read.includes(m.id)||m.from==D.me?'':'unread'}" onclick="openM('${m.id}')">${esc(F=='sent'?'Do: '+m.to.concat(m.cc).map(nm).join(', '):nm(m.from))}<small>${esc(m.subject||'(bez tematu)')} · ${new Date(m.time*1000).toLocaleTimeString('pl',{hour:'2-digit',minute:'2-digit'})}</small></div>`).join('')||'<p style="padding:14px;color:#777">Pusto</p>';
 if(cur)show(cur);else $('#view').innerHTML='<p style="color:#777">Wybierz wiadomość.</p>'}
function openM(id){cur=id;api('/api/flag',{id,act:'read'});if(!D.read.includes(id))D.read.push(id);render()}
function show(id){const m=D.msgs.find(x=>x.id==id);if(!m)return;
 let body=esc(m.body).replace('[[LINK]]','<a href="/weryfikacja">https://k1asa.lab/weryfikacja-konta</a>');
 $('#view').innerHTML=`<h2>${esc(m.subject||'(bez tematu)')}</h2><div class="hdr"><b>Od:</b> ${who([m.from])}<br><b>Do:</b> ${who(m.to)||'—'}${m.cc.length?'<br><b>DW:</b> '+who(m.cc):''}${m.bcc.length?'<br><b>UDW:</b> '+who(m.bcc):''}<br><small>${new Date(m.time*1000).toLocaleString('pl')}</small></div><div class="body">${body}</div>
 ${m.attach.map(a=>`<a class="att" href="/plik" target="_blank">📎 ${esc(a)}</a>`).join('')}
 <div class="btns"><button onclick="reply('${m.id}',0)">↩ Odpowiedz</button><button onclick="reply('${m.id}',1)">↩↩ Odpowiedz wszystkim</button><button onclick="fwd('${m.id}')">➜ Przekaż</button>
 ${m.from!=D.me&&!D.spam.includes(m.id)?`<button class="warn" onclick="spam('${m.id}',1)">⚠ Zgłoś phishing</button><button onclick="spam('${m.id}',0)">Spam</button>`:''}</div>`}
async function spam(id,ph){await api('/api/flag',{id,act:'spam',phishing:ph});alert(ph?'Zgłoszono phishing. Wiadomość przeniesiona do Spamu.':'Przeniesiono do Spamu.');cur=null;load()}
function form(o){F='';cur=null;document.querySelectorAll('nav button[data-f]').forEach(b=>b.classList.remove('on'));$('#list').innerHTML='';
 const opts=D.everyone.filter(a=>a!=D.me).concat(Object.keys(D.groups)).map(a=>`<option value="${esc(a)}">`).join('');
 $('#view').innerHTML=`<div class="form"><h2>${o.title}</h2><datalist id="adr">${opts}</datalist>
 <label>Do</label><input id="f_to" list="adr" value="${esc(o.to||'')}"><label>DW (kopia: wszyscy widzą)</label><input id="f_cc" list="adr" value="${esc(o.cc||'')}">
 <label>UDW (ukryta kopia: inni nie widzą)</label><input id="f_bcc" list="adr"><div class="hint">Kilka adresów oddziel przecinkiem. Możesz wpisać nazwę swojej grupy.</div>
 <label>Temat</label><input id="f_s" value="${esc(o.subject||'')}"><label>Treść</label><textarea id="f_b">${esc(o.body||'')}</textarea>
 ${o.att?`<div class="att">📎 ${esc(o.att)}</div>`:''}<div><button onclick="doSend()">Wyślij</button><button onclick="folder('in')">Anuluj</button></div><div class="err" id="ferr"></div></div>`;
 window._o=o}
function compose(){form({title:'Nowa wiadomość'})}
function quote(m){return '\n\n----- '+nm(m.from)+' napisał(a):\n'+m.body}
function reply(id,all){const m=D.msgs.find(x=>x.id==id);const to=m.from==D.me?m.to:[m.from];const cc=all?m.to.concat(m.cc).filter(a=>a!=D.me&&!to.includes(a)):[];
 form({title:'Odpowiedź',to:to.join(', '),cc:cc.join(', '),subject:(m.subject.startsWith('Re:')?'':'Re: ')+m.subject,body:quote(m),reply:id})}
function fwd(id){const m=D.msgs.find(x=>x.id==id);form({title:'Przekaż dalej',subject:'Fwd: '+m.subject,body:quote(m),fwd:id,att:m.attach.join(', ')})}
async function doSend(){const o=window._o;const j=await api('/api/send',{to:$('#f_to').value,cc:$('#f_cc').value,bcc:$('#f_bcc').value,subject:$('#f_s').value,body:$('#f_b').value,reply:o.reply||null,fwd:o.fwd||null});
 if(j.error){$('#ferr').textContent=j.error;return}if(!$('#f_s').value.trim())alert('Wysłano, ale bez tematu! Zawsze wpisuj temat.');F='sent';load()}
function contacts(){F='cnt';cur=null;render2()}
function render2(){document.querySelectorAll('nav button[data-f]').forEach(b=>b.classList.toggle('on',b.dataset.f=='cnt'));$('#list').innerHTML='';
 const others=D.everyone.filter(a=>a!=D.me&&!D.contacts.includes(a));
 $('#view').innerHTML=`<div class="form"><h2>Kontakty</h2><ul class="cnt">${D.contacts.map(a=>`<li>${esc(nm(a))} &lt;${esc(a)}&gt;</li>`).join('')||'<li>Brak kontaktów</li>'}</ul>
 <label>Dodaj kontakt (adres e-mail)</label><input id="c_a" list="all"><datalist id="all">${others.map(a=>`<option value="${esc(a)}">`).join('')}</datalist><button onclick="addC()">Dodaj</button>
 <h2 style="margin-top:28px">Grupy (listy mailingowe)</h2><ul class="cnt">${Object.entries(D.groups).map(([g,m])=>`<li><b>${esc(g)}</b>: ${m.map(nm).map(esc).join(', ')}</li>`).join('')||'<li>Brak grup</li>'}</ul>
 <label>Nazwa nowej grupy (jedno słowo)</label><input id="g_n" placeholder="np. Projekt7A"><label>Kto należy do grupy (z kontaktów)</label>
 ${D.contacts.map(a=>`<label style="color:#222"><input type="checkbox" class="gm" value="${esc(a)}" style="width:auto"> ${esc(nm(a))}</label>`).join('')||'<div class="hint">Najpierw dodaj kontakty.</div>'}
 <button onclick="addG()">Utwórz grupę</button><div class="err" id="cerr"></div></div>`}
async function addC(){const j=await api('/api/contact',{addr:$('#c_a').value});if(j.error){$('#cerr').textContent=j.error;return}D=await api('/api/box');render2()}
async function addG(){const mem=[...document.querySelectorAll('.gm:checked')].map(x=>x.value);const j=await api('/api/group',{name:$('#g_n').value,members:mem});if(j.error){$('#cerr').textContent=j.error;return}D=await api('/api/box');render2()}
load();setInterval(async()=>{if(F&&F!='cnt'&&!document.querySelector('.form')){D=await api('/api/box');if(!D.login)render()}},8000);
</script></body></html>"""


if __name__ == "__main__":
    if not os.path.exists(DATA):
        save()
    print("Poczta klasowa: http://<ten Mac>:%d" % PORT)
    print("Nauczyciel:     http://localhost:%d/nauczyciel?k=%s" % (PORT, db["key"]), flush=True)
    ThreadingHTTPServer(("", PORT), H).serve_forever()
