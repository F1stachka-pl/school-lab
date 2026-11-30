#!/usr/bin/env python3
"""Voice typing lesson ("Głos zamiast klawiatury", 9th grade): works with students' phones,
the classroom PCs have no microphones.

Students open http://<Mac>:8771 on the phone (same Wi-Fi as the Mac) and on the PC and sign in
with the same name: both devices share one account. Each round shows a text; the student
taps Start, dictates it with the phone keyboard microphone (Gboard / iPhone dictation) or types
it on the PC, and sends it. The server scores word accuracy and speed (words per minute)
and shows the mistakes. The teacher page (/nauczyciel?k=<key>, printed at start) shows
the class table, keyboard-vs-voice averages and the students' conclusions.

State: data/glos.json (data/ is never in the repository).
"""
import html
import json
import os
import re
import secrets
import socket
import threading
import time
import unicodedata
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT = 8771
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
DATA = os.path.join(ROOT, "data", "glos.json")
lock = threading.Lock()

RACE = ("Głosowe wprowadzanie tekstu pomaga osobom, które nie mogą pisać na klawiaturze. "
        "Wystarczy mówić wyraźnie i niezbyt szybko, a telefon sam zamieni mowę na tekst.")
# kind: "voice" = dictate on the phone, "keys" = type on the PC, "free" = answers to questions.
# punct: punctuation marks count as words (the student says "przecinek", "kropka", ...).
ROUNDS = [
    {"id": "r1", "title": "1. Rozgrzewka", "kind": "voice",
     "how": "Podyktuj zdanie na telefonie.",
     "text": "Dzisiaj na lekcji informatyki sprawdzamy, jak dobrze telefon rozumie mowę."},
    {"id": "r2", "title": "2. Łamaniec językowy", "kind": "voice",
     "how": "Podyktuj zdanie na telefonie.",
     "text": "W Szczebrzeszynie chrząszcz brzmi w trzcinie i Szczebrzeszyn z tego słynie."},
    {"id": "r3", "title": "3. Interpunkcja głosem", "kind": "voice", "punct": True,
     "how": "Podyktuj zdanie na telefonie, razem ze znakami interpunkcyjnymi.",
     "text": "Czy wiesz, która jest godzina? Jest już późno, więc wracamy do domu."},
    {"id": "r4", "title": "4. Inny język", "kind": "voice",
     "how": "Podyktuj zdanie po angielsku na telefonie.",
     "text": "Voice typing helps people who cannot use a keyboard or a mouse."},
    {"id": "r5", "title": "5. Wyścig: klawiatura", "kind": "keys",
     "how": "Przepisz tekst na klawiaturze komputera.",
     "text": RACE},
    {"id": "r6", "title": "6. Wyścig: głos", "kind": "voice",
     "how": "Podyktuj ten sam tekst na telefonie.",
     "text": RACE},
    {"id": "r7", "title": "7. Wnioski", "kind": "free",
     "how": "Odpowiedz na pytania.",
     "questions": ["Co było szybsze: klawiatura czy głos? O ile?",
                   "Jakie słowa telefon rozumiał źle? Dlaczego, Twoim zdaniem?",
                   "Komu głosowe wprowadzanie tekstu najbardziej pomaga? Podaj 2 przykłady.",
                   "Kiedy NIE warto dyktować (pomyśl o hałasie i prywatności)?"]},
]
BY_ID = {r["id"]: r for r in ROUNDS}
MOBILE = re.compile(r"Mobi|Android|iPhone|iPad", re.I)


def load():
    try:
        with open(DATA, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return {"key": secrets.token_hex(4), "users": {}, "sessions": {}}


db = load()


def save():
    tmp = DATA + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(db, f, ensure_ascii=False)
    os.replace(tmp, DATA)


def ukey(name):
    s = unicodedata.normalize("NFKD", " ".join(name.lower().split()).replace("ł", "l"))
    return s.encode("ascii", "ignore").decode() or name.lower()


def words(text, punct=False):
    """Words for scoring: lower case, no punctuation (or punctuation as separate words)."""
    t = text.lower().replace("’", "'")
    if punct:
        return re.findall(r"[^\W_]+(?:'[^\W_]+)?|[,.?!]", t)
    return re.findall(r"[^\W_]+(?:'[^\W_]+)?", t)


def align(ref, hyp):
    """Word alignment (Levenshtein). Returns the operations: ok, sub, del (missing), ins (extra)."""
    n, m = len(ref), len(hyp)
    d = [[0] * (m + 1) for _ in range(n + 1)]
    for i in range(n + 1):
        d[i][0] = i
    for j in range(m + 1):
        d[0][j] = j
    for i in range(1, n + 1):
        for j in range(1, m + 1):
            d[i][j] = min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + (ref[i - 1] != hyp[j - 1]))
    ops, i, j = [], n, m
    while i or j:
        if i and j and d[i][j] == d[i - 1][j - 1] + (ref[i - 1] != hyp[j - 1]):
            ops.append(["ok", ref[i - 1]] if ref[i - 1] == hyp[j - 1] else ["sub", ref[i - 1], hyp[j - 1]])
            i, j = i - 1, j - 1
        elif i and d[i][j] == d[i - 1][j] + 1:
            ops.append(["del", ref[i - 1]])
            i -= 1
        else:
            ops.append(["ins", hyp[j - 1]])
            j -= 1
    return ops[::-1], d[n][m]


def score(rnd, text, secs):
    ref, hyp = words(rnd["text"], rnd.get("punct")), words(text, rnd.get("punct"))
    ops, errs = align(ref, hyp)
    acc = max(0, round(100 * (1 - errs / max(1, len(ref)))))
    wpm = round(len(words(rnd["text"])) / max(secs, 1) * 60) if secs else 0
    return {"acc": acc, "wpm": wpm, "secs": round(secs or 0), "ops": ops}


def lan_ip():
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        s.connect(("192.168.255.255", 1))   # no packet is sent: only picks the outgoing interface
        return s.getsockname()[0]
    except OSError:
        return "localhost"
    finally:
        s.close()


class H(BaseHTTPRequestHandler):
    def log_message(self, fmt, *a):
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

    def json(self, obj, **kw):
        return self.send_body(json.dumps(obj, ensure_ascii=False), "application/json", **kw)

    def me(self):
        m = re.search(r"gk=([0-9a-f]+)", self.headers.get("Cookie", ""))
        return db["sessions"].get(m.group(1)) if m else None

    def do_GET(self):
        u = urllib.parse.urlsplit(self.path)
        q = urllib.parse.parse_qs(u.query)
        if u.path == "/":
            return self.send_body(PAGE)
        if u.path == "/nauczyciel":
            if q.get("k", [""])[0] != db["key"]:
                return self.send_body("Brak dostępu", code=403)
            return self.send_body(teacher_page())
        if u.path == "/api/me":
            with lock:
                me = self.me()
                uu = db["users"].get(me) if me else None
                if not uu:
                    return self.json({"login": True})
                public = [{k: v for k, v in r.items()} for r in ROUNDS]
                return self.json({"name": uu["name"], "rounds": public, "res": uu["res"],
                                  "mobile": bool(MOBILE.search(self.headers.get("User-Agent", "")))})
        return self.send_body("Nie ma", code=404)

    def do_POST(self):
        u = urllib.parse.urlsplit(self.path)
        n = int(self.headers.get("Content-Length") or 0)
        try:
            b = json.loads(self.rfile.read(n) or b"{}") if 0 < n < 100000 else {}
        except ValueError:
            return self.json({}, code=400)
        with lock:
            if u.path == "/api/login":
                name = " ".join(str(b.get("name", "")).split())[:40]
                if len(name) < 2:
                    return self.json({"error": "Wpisz imię i nazwisko"})
                k = ukey(name)
                db["users"].setdefault(k, {"name": name, "res": {}})
                tok = secrets.token_hex(12)
                db["sessions"][tok] = k
                save()
                return self.json({"ok": 1}, headers={"Set-Cookie": "gk=%s; Path=/; Max-Age=86400" % tok})
            if u.path == "/api/teacher":
                if b.get("k") != db["key"]:
                    return self.json({}, code=403)
                if b.get("act") == "reset":
                    db.update({"users": {}, "sessions": {}})
                    save()
                return self.json({"ok": 1})
            me = self.me()
            uu = db["users"].get(me) if me else None
            if not uu:
                return self.json({"error": "Zaloguj się ponownie"})
            if u.path == "/api/send":
                rnd = BY_ID.get(str(b.get("round")))
                text = str(b.get("text", ""))[:3000]
                if not rnd:
                    return self.json({"error": "Nie ma takiej rundy"})
                if not text.strip():
                    return self.json({"error": "Pole jest puste"})
                dev = "telefon" if MOBILE.search(self.headers.get("User-Agent", "")) else "komputer"
                old = uu["res"].get(rnd["id"], {})
                if rnd["kind"] == "free":
                    uu["res"][rnd["id"]] = {"text": text, "dev": dev, "time": time.time()}
                    save()
                    return self.json({"ok": 1})
                try:
                    secs = min(3600.0, max(0.0, float(b.get("secs") or 0)))
                except (TypeError, ValueError):
                    secs = 0.0
                s = score(rnd, text, secs)
                s.update(text=text, dev=dev, time=time.time(), tries=old.get("tries", 0) + 1)
                # The best try stays: accuracy first, then speed.
                if not old or (s["acc"], s["wpm"]) >= (old.get("acc", 0), old.get("wpm", 0)):
                    uu["res"][rnd["id"]] = s
                else:
                    old["tries"] = s["tries"]
                save()
                return self.json({"ok": 1, "last": s, "best": uu["res"][rnd["id"]]})
        return self.json({}, code=404)


def avg(xs):
    xs = [x for x in xs if x]
    return round(sum(xs) / len(xs)) if xs else 0


def teacher_page():
    scored = [r for r in ROUNDS if r["kind"] != "free"]
    heads = "".join("<th>%s</th>" % html.escape(r["title"]) for r in scored)
    rows, keys, voice = [], [], []
    for k, u in sorted(db["users"].items(), key=lambda x: x[1]["name"].lower()):
        cells = ""
        for r in scored:
            x = u["res"].get(r["id"])
            if x:
                cls = "ok" if x["acc"] >= 90 else "mid" if x["acc"] >= 60 else "bad"
                cells += '<td class="%s">%d%%<br><small>%d sł/min · %s · %d×</small></td>' % (
                    cls, x["acc"], x["wpm"], x["dev"], x.get("tries", 1))
            else:
                cells += '<td class="no">·</td>'
        rows.append("<tr><td><b>%s</b></td>%s</tr>" % (html.escape(u["name"]), cells))
        a, v = u["res"].get("r5"), u["res"].get("r6")
        if a:
            keys.append(a["wpm"])
        if v:
            voice.append(v["wpm"])
    q = BY_ID["r7"]["questions"]
    answers = "".join("<li><b>%s</b> <small>(%s)</small><div class='ans'>%s</div></li>" % (
        html.escape(u["name"]), u["res"]["r7"]["dev"], html.escape(u["res"]["r7"]["text"]))
        for u in db["users"].values() if u["res"].get("r7"))
    return TEACHER_PAGE % {
        "n": len(db["users"]), "heads": heads, "key": db["key"], "url": "http://%s:%d" % (lan_ip(), PORT),
        "rows": "".join(rows) or '<tr><td colspan="8">Nikt się jeszcze nie zalogował.</td></tr>',
        "kb": avg(keys), "vc": avg(voice), "kbn": len(keys), "vcn": len(voice),
        "q": "".join("<li>%s</li>" % html.escape(x) for x in q), "answers": answers or "<li>Brak.</li>"}


TEACHER_PAGE = """<!doctype html><html lang="pl"><head><meta charset="utf-8"><title>Głos zamiast klawiatury: nauczyciel</title>
<meta http-equiv="refresh" content="10"><style>
body{font:15px Arial,sans-serif;margin:20px;color:#222}table{border-collapse:collapse}td,th{border:1px solid #ccc;padding:5px 9px;text-align:center}
td:first-child{text-align:left}.ok{background:#c8e6c9}.mid{background:#fff3c4}.bad{background:#ffcdd2}.no{color:#bbb}small{color:#555}
.url{font-size:44px;font-weight:bold;color:#1a73e8;margin:6px 0 18px}.race{font-size:22px}.ans{white-space:pre-wrap;margin:4px 0 12px}
button{font:inherit;padding:7px 14px}
</style></head><body><h2>Głos zamiast klawiatury: nauczyciel</h2>
<p>Adres dla uczniów (telefon w tej samej sieci Wi-Fi co Mac, i komputer):</p><div class="url">%(url)s</div>
<p>Uczniów: %(n)s. Strona odświeża się co 10 s.</p>
<p class="race">Wyścig: klawiatura <b>%(kb)s</b> sł/min (%(kbn)s uczn.) · głos <b>%(vc)s</b> sł/min (%(vcn)s uczn.)</p>
<table><tr><th>Uczeń</th>%(heads)s</tr>%(rows)s</table>
<p><small>Najlepsza próba: dokładność (procent słów bez błędu), słowa na minutę, urządzenie, liczba prób.</small></p>
<h3>7. Wnioski</h3><ol>%(q)s</ol><ul>%(answers)s</ul>
<p><button onclick="if(confirm('Usunąć wszystkich uczniów i wyniki?'))fetch('/api/teacher',{method:'POST',body:JSON.stringify({k:'%(key)s',act:'reset'})}).then(()=>location.reload())">Wyczyść wszystko (nowa klasa)</button></p>
</body></html>"""

PAGE = r"""<!doctype html><html lang="pl"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>Głos zamiast klawiatury</title><style>
*{box-sizing:border-box}body{margin:0;font:17px Arial,sans-serif;color:#202124;background:#f3f6fb}
header{padding:12px 16px;background:#1a73e8;color:#fff;display:flex;gap:10px;align-items:center}header b{font-size:19px}header span{margin-left:auto;font-size:14px}
main{max-width:760px;margin:0 auto;padding:12px}.card{background:#fff;border-radius:12px;padding:16px;margin:12px 0;box-shadow:0 1px 4px #0002}
.tabs{display:flex;flex-wrap:wrap;gap:6px}.tabs button{border:1px solid #c7d3e6;background:#fff;border-radius:16px;padding:6px 12px;font:inherit;font-size:15px}
.tabs button.on{background:#1a73e8;color:#fff;border-color:#1a73e8}.tabs button.done{border-color:#188038}
.ref{font-size:21px;line-height:1.5;padding:12px;background:#f8fafd;border-left:4px solid #1a73e8;border-radius:6px}
.how{color:#555;margin:8px 0}.dev{color:#b06000;font-weight:bold}textarea{width:100%;height:150px;font:inherit;font-size:19px;padding:10px;border:2px solid #c7d3e6;border-radius:8px}
.big{font:inherit;font-size:19px;padding:11px 22px;border-radius:24px;border:0;background:#1a73e8;color:#fff;margin:10px 8px 0 0}
.big.sec{background:#e8eef7;color:#1a73e8}.big:disabled{opacity:.4}.timer{font-size:28px;font-weight:bold;margin-left:6px;vertical-align:middle}
.res{font-size:20px}.res b{font-size:30px}.diff{line-height:2;margin-top:8px}.diff span{padding:2px 5px;border-radius:4px;margin-right:3px}
.sub{background:#ffcdd2}.del{background:#ffe0b2;text-decoration:line-through}.ins{background:#e1bee7}.okw{background:#e6f4ea}
.err{color:#c5221f}.q{margin-top:10px;font-weight:bold}small{color:#666}
</style></head><body>
<header><b>🎤 Głos zamiast klawiatury</b><span id="who"></span></header><main>
<div class="card" id="login" hidden><h2>Zaloguj się</h2>
<input id="nm" style="width:100%;font:inherit;font-size:19px;padding:9px" placeholder="Imię i nazwisko"><button class="big" onclick="login()">Dalej</button><div class="err" id="lerr"></div></div>
<div id="app" hidden><div class="card"><div class="tabs" id="tabs"></div></div><div class="card" id="round"></div></div></main>
<script>
let D=null,R=null,t0=null,tick=null;
const $=s=>document.querySelector(s),esc=s=>String(s).replace(/[&<>"]/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
async function api(p,b){const r=await fetch(p,b?{method:'POST',body:JSON.stringify(b)}:{});return r.json()}
async function load(){D=await api('/api/me');if(D.login){$('#login').hidden=false;$('#app').hidden=true;return}
 $('#login').hidden=true;$('#app').hidden=false;$('#who').textContent=D.name+(D.mobile?' · telefon':' · komputer');
 if(!R)R=D.rounds[0].id;tabs();show()}
async function login(){const j=await api('/api/login',{name:$('#nm').value});if(j.error){$('#lerr').textContent=j.error;return}load()}
function tabs(){$('#tabs').innerHTML=D.rounds.map(r=>`<button class="${r.id==R?'on':''} ${D.res[r.id]?'done':''}" onclick="go('${r.id}')">${esc(r.title)}${D.res[r.id]&&D.res[r.id].acc!==undefined?' · '+D.res[r.id].acc+'%':D.res[r.id]?' ✔':''}</button>`).join('')}
function go(id){R=id;stop();tabs();show()}
function stop(){clearInterval(tick);tick=null;t0=null}
function secs(){return t0?(Date.now()-t0)/1000:0}
function fmt(s){s=Math.floor(s);return Math.floor(s/60)+':'+String(s%60).padStart(2,'0')}
function show(){const r=D.rounds.find(x=>x.id==R),best=D.res[r.id];
 const devHint=r.kind=='voice'&&!D.mobile?'<p class="dev">📱 Telefon</p>':r.kind=='keys'&&D.mobile?'<p class="dev">💻 Komputer</p>':'';
 if(r.kind=='free'){const prev=best?best.text:r.questions.map((q,i)=>(i+1)+'. '+q+'\n').join('\n');
  $('#round').innerHTML=`<h2>${esc(r.title)}</h2><p class="how">${esc(r.how)}</p><textarea id="tx" style="height:300px">${esc(prev)}</textarea>
  <button class="big" onclick="send()">Wyślij</button><div id="out">${best?'<p>✔ Wysłano. Możesz poprawić i wysłać jeszcze raz.</p>':''}</div>`;return}
 $('#round').innerHTML=`<h2>${esc(r.title)}</h2><p class="how">${esc(r.how)}</p>${devHint}<div class="ref">${esc(r.text)}</div>
  <p><button class="big" id="st" onclick="start()">▶ Start</button><span class="timer" id="tm">0:00</span></p>
  <textarea id="tx"  disabled
   ${r.kind=='keys'?'onpaste="return false" ondrop="return false"':''}></textarea>
  <button class="big" id="sd" onclick="send()" disabled>Wyślij</button><button class="big sec" onclick="show()">Od nowa</button>
  <div id="out">${best?resHtml(best,'Twój najlepszy wynik'):''}</div>`}
function start(){t0=Date.now();$('#tx').disabled=false;$('#sd').disabled=false;$('#st').disabled=true;$('#tx').focus();
 tick=setInterval(()=>{$('#tm').textContent=fmt(secs())},250)}
function resHtml(s,label){const d=s.ops.map(o=>o[0]=='ok'?`<span class="okw">${esc(o[1])}</span>`:o[0]=='sub'?`<span class="sub" title="miało być: ${esc(o[1])}">${esc(o[2])} <small>(${esc(o[1])})</small></span>`:o[0]=='del'?`<span class="del" title="brakuje">${esc(o[1])}</span>`:`<span class="ins" title="niepotrzebne">${esc(o[1])}</span>`).join('');
 return `<div class="res">${label}: dokładność <b>${s.acc}%</b> · szybkość <b>${s.wpm}</b> słów/min · czas ${fmt(s.secs)}</div>
  <div class="diff">${d}</div>`}
async function send(){const r=D.rounds.find(x=>x.id==R),text=$('#tx').value,s=secs();
 const j=await api('/api/send',{round:R,text,secs:s});if(j.error){alert(j.error);return}
 if(r.kind=='free'){D=await api('/api/me');tabs();show();return}
 stop();D=await api('/api/me');tabs();$('#st').disabled=false;$('#tx').disabled=true;$('#sd').disabled=true;
 $('#out').innerHTML=resHtml(j.last,'Ta próba')+(j.best!==j.last&&j.best.acc!==j.last.acc?'<p><small>Najlepszy wynik: '+j.best.acc+'%</small></p>':'')}
load();
</script></body></html>"""


if __name__ == "__main__":
    if not os.path.exists(DATA):
        save()
    ip = lan_ip()
    print("Głos zamiast klawiatury (uczniowie, telefon i komputer): http://%s:%d" % (ip, PORT))
    print("Nauczyciel (projektor):                                 http://localhost:%d/nauczyciel?k=%s" % (PORT, db["key"]), flush=True)
    ThreadingHTTPServer(("", PORT), H).serve_forever()
