#!/usr/bin/env python3
"""Class cloud ("Chmura klasy") for the grade-7 summary lesson on cloud services and online
translators. A small Google-Drive-like site on the teacher's Mac: works without internet
(only the translator tasks need it), Google accounts or e-mail.

Students open http://<Mac>:8771 and sign in with their name. They get their own drive:
folders, upload, download, documents edited in the browser with version history, comments,
sharing with classmates (view / comment / edit) or by link, a trash and a quiz.
Every new account starts with a broken document "Wiersz" (restore the old version) and
"Wypracowanie" in the trash. The teacher shares "Teksty do tłumaczenia", "Ankieta klasy"
and a poster to download with everyone.

The Check step on a student PC asks /api/wynik: the points of the accounts used from that
PC's address since Prepare. The teacher page (/nauczyciel?k=<key>) shows every student.

State: data/chmura.json, uploaded files in data/chmura-pliki/ (data/ is never in the repository).
"""
import hashlib
import html
import json
import os
import re
import secrets
import struct
import threading
import time
import unicodedata
import urllib.parse
import zlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT = int(os.environ.get("CHMURA_PORT") or 8771)
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
DIR = os.environ.get("CHMURA_DIR") or os.path.join(ROOT, "data")     # another folder for tests
DATA = os.path.join(DIR, "chmura.json")
BLOBS = os.path.join(DIR, "chmura-pliki")
TEACHER = "nauczyciel"
EVERYONE = "*"
MAX_FILE = 25 * 1024 * 1024
QUOTA = 100 * 1024 * 1024
ROLES = {"view": 1, "comment": 2, "edit": 3, "owner": 4}
ROLE_PL = {"view": "Może wyświetlać", "comment": "Może komentować", "edit": "Może edytować", "owner": "Właściciel"}
lock = threading.Lock()

POEM = """Zima w mieście

Śnieg na dachach, śnieg na drzewach,
wiatr za oknem cicho śpiewa.
Dzieci lepią w parku bałwana,
zabawa trwa tam już od rana."""
POEM_BROKEN = """Zima w mieście

asdfgh jkl ha ha ha
ktoś tu namieszał :)"""
ESSAY = """Moje wakacje

W wakacje pojechałem z rodziną nad morze. Codziennie kąpaliśmy się i budowaliśmy zamki z piasku.
Najbardziej podobał mi się rejs statkiem."""
TEXTS = """TEKSTY DO TŁUMACZENIA

1. Z polskiego na angielski:
Jutro jedziemy na wycieczkę do Krakowa. Weź ze sobą kanapki i ciepłą kurtkę.

2. Z niemieckiego na polski:
Der Hund schläft unter dem Tisch und die Katze spielt im Garten.

3. Z hiszpańskiego na polski:
Mañana va a llover, así que no olvides tu paraguas.

4. Dla chętnych: przetłumacz na angielski przysłowie „Mieć muchy w nosie”.
Czy tłumacz zrozumiał, co ono znaczy? Napisz, co znaczy naprawdę."""
SURVEY = """ANKIETA KLASY

Jaki jest Twój ulubiony przedmiot w szkole?
Odpowiedz komentarzem (przycisk „Komentarze” obok dokumentu)."""
POSTER = "Plakat - dzień otwarty.png"

QUIZ = [
    ("Co to jest chmura (usługa w chmurze)?",
     ["Pliki i programy na serwerach w internecie, dostępne z każdego urządzenia",
      "Program, który przyspiesza komputer", "Folder na pulpicie"], 0),
    ("Która z tych usług jest chmurą?", ["Paint", "Dysk Google (Google Drive)", "Kalkulator"], 1),
    ("Udostępniasz plik z prawem „Może wyświetlać”. Kolega:",
     ["może zmienić plik", "może usunąć plik", "może tylko oglądać plik"], 2),
    ("Usunąłeś plik w chmurze. Gdzie on najpierw trafia?", ["Do kosza", "Znika na zawsze", "Do poczty"], 0),
    ("Tłumacz online przetłumaczył przysłowie słowo w słowo. Co robisz?",
     ["Zawsze mu wierzę", "Sprawdzam sens i poprawiam tłumaczenie", "Nie tłumaczę już niczego"], 1),
    ("Czego nie wpisujesz do tłumacza online?",
     ["Haseł i danych osobowych", "Zdań z podręcznika", "Nazw miast"], 0),
]


# ------------------------------------------------------------------ text helpers

def norm(s):
    s = unicodedata.normalize("NFKD", (s or "").lower().replace("ł", "l"))
    return "".join(c for c in s if not unicodedata.combining(c))


CYR = dict(zip("абвгдеёжзийклмнопрстуфхцчшщъыьэюяіїєґ",
               "a b v g d e e zh z i i k l m n o p r s t u f h c ch sh sch  y  e yu ya i i e g".split(" ")))


def latin(s):
    return "".join(CYR.get(c, c) for c in norm(s))


def words(s):
    return re.findall(r"[a-z0-9]+", latin(s))


def lev(a, b):
    """Edit distance; two swapped letters ("Projket") count as one typo."""
    d = [[i + j if i * j == 0 else 0 for j in range(len(b) + 1)] for i in range(len(a) + 1)]
    for i in range(1, len(a) + 1):
        for j in range(1, len(b) + 1):
            d[i][j] = min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + (a[i - 1] != b[j - 1]))
            if i > 1 and j > 1 and a[i - 1] == b[j - 2] and a[i - 2] == b[j - 1]:
                d[i][j] = min(d[i][j], d[i - 2][j - 2] + 1)
    return d[-1][-1]


def like(name, options, tol=None):
    """Loose name match: typos, Polish letters, Cyrillic, another word around ("Mój Projekt 2")."""
    n = "".join(words(name))
    for o in options:
        o = "".join(words(o))
        if not o:
            continue
        t = max(1, len(o) // 5) if tol is None else tol
        if o in n or lev(n, o) <= t:
            return True
        for w in words(name):
            if len(w) >= 4 and lev(w, o) <= t:
                return True
    return False


def name_key(name):
    return " ".join(sorted(words(name)))


def hits(text, groups):
    """How many word groups have a word in the text. A group: exact words and prefixes ("ogrod*")."""
    ws = set(words(text))
    n = 0
    for g in groups:
        for p in g:
            if (p.endswith("*") and any(w.startswith(p[:-1]) for w in ws)) or p in ws:
                n += 1
                break
    return n


T1 = [["tomorrow"], ["trip", "trips", "excursion", "journey", "tour", "outing"], ["krakow", "cracow"],
      ["sandwich*"], ["jacket*", "coat*"], ["warm"]]
# Texts 2 and 3 should go into Polish, but a correct translation into English or Ukrainian
# (pupils pick the wrong target language) also counts: the pupil did use the translator.
T2 = [["pies", "psa", "piesek", "dog", "dogs", "sobak*"], ["spi", "spia", "spal", "sleep*", "spit", "spyt*"],
      ["stol*", "table"], ["kot", "kotek", "kota", "cat", "cats", "kit"], ["bawi*", "play*", "gra*"],
      ["ogrod*", "garden*", "sad", "sadu"]]
T3 = [["jutr*", "tomorrow", "zavtr*"], ["pada*", "deszcz*", "padac", "rain*", "dosch*"], ["zapom*", "forget*", "forgot*", "zabud*"],
      ["parasol*", "umbrella*"]]
T4 = [["fly", "flies"], ["nose"], ["mood", "grumpy", "sulk*", "angry", "upset", "zly", "obrazony", "foch*", "humor*", "dasa*"]]


# ------------------------------------------------------------------ PNG poster (no libraries)

FONT = {  # 5x7
    "D": "11110 10001 10001 10001 10001 10001 11110", "Z": "11111 00001 00010 00100 01000 10000 11111",
    "I": "01110 00100 00100 00100 00100 00100 01110", "E": "11111 10000 10000 11110 10000 10000 11111",
    "N": "10001 11001 10101 10011 10001 10001 10001", "O": "01110 10001 10001 10001 10001 10001 01110",
    "T": "11111 00100 00100 00100 00100 00100 00100", "W": "10001 10001 10001 10101 10101 10101 01010",
    "A": "01110 10001 10001 11111 10001 10001 10001", "R": "11110 10001 10001 11110 10100 10010 10001",
    "Y": "10001 10001 01010 00100 00100 00100 00100", "S": "01111 10000 10000 01110 00001 00001 11110",
    "K": "10001 10010 10100 11000 10100 10010 10001", "L": "10000 10000 10000 10000 10000 10000 11111",
    "C": "01110 10001 10000 10000 10000 10001 01110", "1": "00100 01100 00100 00100 00100 00100 01110",
    "2": "01110 10001 00001 00010 00100 01000 11111", "0": "01110 10011 10101 10101 11001 10001 01110",
    "6": "00110 01000 10000 11110 10001 10001 01110", " ": "00000 00000 00000 00000 00000 00000 00000",
}


def poster_png():
    w, h = 600, 400
    px = [[(250 - y // 4, 230 - y // 5, 120 + y // 4) for x in range(w)] for y in range(h)]

    def text(s, x0, y0, sc, col):
        for k, ch in enumerate(s):
            rows = FONT.get(ch, FONT[" "]).split()
            for ry, row in enumerate(rows):
                for rx, bit in enumerate(row):
                    if bit == "1":
                        for dy in range(sc):
                            for dx in range(sc):
                                x, y = x0 + (k * 6 + rx) * sc + dx, y0 + ry * sc + dy
                                if 0 <= x < w and 0 <= y < h:
                                    px[y][x] = col
    for y in range(250, 400):          # green hill
        for x in range(w):
            if (x - 300) ** 2 / 9 + (y - 420) ** 2 < 170 ** 2:
                px[y][x] = (70, 160, 80)
    for y in range(40, 110):           # sun
        for x in range(480, 560):
            if (x - 520) ** 2 + (y - 75) ** 2 < 32 ** 2:
                px[y][x] = (255, 210, 40)
    text("DZIEN OTWARTY", 40, 120, 7, (180, 20, 40))
    text("SZKOLA 12 12 2026", 70, 200, 5, (40, 40, 90))
    raw = b"".join(b"\x00" + bytes(c for p in row for c in p) for row in px)

    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


# ------------------------------------------------------------------ state

def load():
    try:
        with open(DATA, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return {"key": secrets.token_hex(4), "users": {}, "sessions": {}, "items": {}}


db = load()


def save():
    tmp = DATA + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(db, f, ensure_ascii=False)
    os.replace(tmp, DATA)


def new_id():
    return secrets.token_hex(5)


def add_item(owner, kind, name, parent=None, text="", **extra):
    it = {"id": new_id(), "owner": owner, "kind": kind, "name": name[:80], "parent": parent, "trashed": None,
          "created": time.time(), "modified": time.time(), "mby": owner, "size": len(text.encode()),
          "text": text, "versions": [], "shares": {}, "link": None, "comments": [], "downloads": []}
    it.update(extra)
    db["items"][it["id"]] = it
    return it


def blob_path(it):
    return os.path.join(BLOBS, it["id"])


def setup_teacher():
    """The teacher's shared files: created once, recreated when missing."""
    have = {it.get("tag") for it in db["items"].values() if it["owner"] == TEACHER}
    if "texts" not in have:
        add_item(TEACHER, "doc", "Teksty do tłumaczenia", text=TEXTS, tag="texts", shares={EVERYONE: "view"})
    if "survey" not in have:
        add_item(TEACHER, "doc", "Ankieta klasy", text=SURVEY, tag="survey", shares={EVERYONE: "comment"})
    poster = next((it for it in db["items"].values() if it.get("tag") == "poster"), None)
    if not poster or not os.path.exists(blob_path(poster)):
        data = poster_png()
        if not poster:
            poster = add_item(TEACHER, "file", POSTER, tag="poster", shares={EVERYONE: "view"})
        with open(blob_path(poster), "wb") as f:
            f.write(data)
        poster.update(size=len(data), sha=hashlib.sha256(data).hexdigest()[:16])


def new_user(name):
    uid = new_id()
    db["users"][uid] = {"name": name.strip()[:60], "key": name_key(name), "created": time.time(), "seen": {}, "quiz": None}
    t = time.time()
    w = add_item(uid, "doc", "Wiersz", text=POEM_BROKEN, tag="poem")
    w.update(created=t - 3600, modified=t - 600, mby="?",
             versions=[{"t": t - 3600, "by": uid, "text": POEM}])
    add_item(uid, "doc", "Wypracowanie", text=ESSAY, tag="essay", trashed=t - 300)
    return uid


def find_user(name, ip):
    """The same account for the same name in any order and spelling of Polish letters. One typo
    is forgiven only on the PC where that account was used: "Anna Nowak" and "Anna Nowik" in
    one class can be two students."""
    k = name_key(name)
    if not k:
        return None
    for uid, u in db["users"].items():
        if u["key"] == k:
            return uid
    if len(k) >= 8:
        close = [uid for uid, u in db["users"].items() if ip in u["seen"] and lev(u["key"], k) <= 1]
        if len(close) == 1:
            return close[0]
    return None


def uname(uid):
    if uid == TEACHER:
        return "Nauczyciel"
    u = db["users"].get(uid)
    return u["name"] if u else "Nieznany"


def parent_of(it):
    return db["items"].get(it["parent"]) if it.get("parent") else None


def role(it, uid):
    if it["owner"] == uid:
        return "owner"
    best, x, seen = None, it, 0
    while x and seen < 50:
        for r in (x["shares"].get(uid), x["shares"].get(EVERYONE)):
            if r and (not best or ROLES[r] > ROLES[best]):
                best = r
        x, seen = parent_of(x), seen + 1
    return best


def hidden(it):
    """In the trash itself or inside a folder that is."""
    x, seen = it, 0
    while x and seen < 50:
        if x.get("trashed"):
            return True
        x, seen = parent_of(x), seen + 1
    return False


def path_of(it):
    out, x, seen = [], parent_of(it), 0
    while x and seen < 50:
        out.insert(0, x)
        x, seen = parent_of(x), seen + 1
    return out


def descendants(it):
    out, todo = [], [it["id"]]
    while todo:
        p = todo.pop()
        for x in db["items"].values():
            if x.get("parent") == p:
                out.append(x)
                todo.append(x["id"])
    return out


def used(uid):
    return sum(x["size"] for x in db["items"].values() if x["owner"] == uid and x["kind"] == "file")


def brief(it, uid):
    return {"id": it["id"], "name": it["name"], "kind": it["kind"], "owner": it["owner"], "ownerName": uname(it["owner"]),
            "modified": it["modified"], "size": it["size"], "role": role(it, uid), "parent": it.get("parent"),
            "shared": bool(it["shares"]) or bool(it["link"]), "trashed": it.get("trashed"),
            "image": it["kind"] == "file" and bool(re.search(r"\.(png|jpe?g|gif|bmp|webp)$", it["name"], re.I))}


# ------------------------------------------------------------------ points

def points(uid):
    """11 points (ordered), notes, bonus for one student."""
    mine = [x for x in db["items"].values() if x["owner"] == uid]
    live = [x for x in mine if not hidden(x)]
    notes, p = [], {}

    def note(t):
        if t not in notes:
            notes.append(t)
    folders = [x for x in live if x["kind"] == "folder"]
    proj = [x for x in folders if like(x["name"], ["projekt", "project", "проект"])]
    p["1 folder Projekt"] = bool(proj or folders)
    if not proj and folders:
        note("folder ma nazwę „%s”" % folders[0]["name"])
    projs = {x["id"] for x in (proj or folders)}

    def in_proj(x):
        return any(a["id"] in projs for a in path_of(x))
    ups = [x for x in mine if x["kind"] == "file"]
    p["2 wgrane zdjęcie"] = bool(ups)
    if ups:
        if not any(brief(x, uid)["image"] for x in ups):
            note("wgrany plik nie jest zdjęciem")
        if not any(in_proj(x) for x in ups):
            note("zdjęcie poza folderem Projekt")
    docs = [x for x in mine if x["kind"] == "doc" and x.get("tag") not in ("poem", "essay")]
    texts = " \n ".join(x["text"] for x in docs)
    named = [x for x in docs if like(x["name"], ["tłumaczenia", "tlumaczenie", "translation", "переклад", "переклади"])]
    trans = [x for x in docs if hits(x["text"], T1) >= 3 or hits(x["text"], T2) >= 3 or hits(x["text"], T3) >= 2]
    p["3 dokument Tłumaczenia"] = bool(named or trans)
    if not named and trans:
        note("dokument z tłumaczeniami ma nazwę „%s”" % trans[0]["name"])
    if (named or trans) and not any(in_proj(x) for x in named + trans):
        note("dokument poza folderem Projekt")
    # The translations also count when written in another document or pasted into a shared one.
    edited = [x for x in db["items"].values() if x["kind"] == "doc" and x["owner"] != uid and x.get("eby") and uid in x["eby"]]
    texts += " \n ".join(x["text"] for x in edited)
    p["4 tekst 1 (angielski)"] = hits(texts, T1) >= 3
    p["5 tekst 2 (niemiecki)"] = hits(texts, T2) >= 3
    p["6 tekst 3 (hiszpański)"] = hits(texts, T3) >= 2
    shared = [x for x in mine if any(k != uid and k in db["users"] for k in x["shares"]) or x["link"]]
    p["7 udostępnienie"] = bool(shared)
    if shared and not any(x in named + trans for x in shared):
        note("udostępniony „%s”" % shared[0]["name"])
    survey = [x for x in db["items"].values() if x.get("tag") == "survey"]
    cs = [x for x in db["items"].values() if any(c["by"] == uid for c in x["comments"])]
    p["8 komentarz w Ankiecie"] = bool(cs)
    if cs and not any(x in survey for x in cs):
        note("komentarz w „%s”" % cs[0]["name"])
    poem = next((x for x in mine if x.get("tag") == "poem"), None)
    pt = latin(poem["text"]) if poem else ""
    p["9 Wiersz przywrócony"] = bool(poem) and "balwana" in pt and "dachach" in pt and "namieszal" not in pt
    essay = next((x for x in mine if x.get("tag") == "essay"), None)
    p["10 Wypracowanie z kosza"] = bool(essay) and not hidden(essay)
    poster = next((x for x in db["items"].values() if x.get("tag") == "poster"), None)
    p["11 Plakat pobrany"] = bool(poster) and uid in poster["downloads"]
    bonus = 1 if hits(texts, T4) >= 2 else 0
    return p, notes, bonus


def quiz_score(uid):
    a = (db["users"].get(uid) or {}).get("quiz")
    if not a:
        return None
    return sum(1 for i, q in enumerate(QUIZ) if i < len(a) and a[i] == q[2])


def merged(uids):
    """One result for everyone who worked at one PC: a point counts if any of them has it."""
    p, notes, bonus, quiz = {}, [], 0, 0
    for uid in uids:
        pu, nu, bu = points(uid)
        for k, v in pu.items():
            p[k] = p.get(k, False) or v
        notes += [n for n in nu if n not in notes]
        bonus = max(bonus, bu)
        quiz = max(quiz, quiz_score(uid) or 0)
    return p, notes, bonus, quiz


# ------------------------------------------------------------------ HTTP

def jdump(o):
    return json.dumps(o, ensure_ascii=False)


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
        self.send_header("X-Content-Type-Options", "nosniff")
        for k, v in (headers or {}).items():
            self.send_header(k, v)
        self.end_headers()
        self.wfile.write(b)

    def json(self, o, code=200, headers=None):
        self.send_body(jdump(o), "application/json; charset=utf-8", code, headers)

    def ip(self):
        return self.client_address[0]

    def me(self):
        m = re.search(r"ck=([0-9a-f]+)", self.headers.get("Cookie", ""))
        uid = db["sessions"].get(m.group(1), {}).get("uid") if m else None
        if uid and uid in db["users"]:
            db["users"][uid]["seen"][self.ip()] = time.time()
            db["sessions"][m.group(1)]["ip"] = self.ip()
            return uid
        return None

    def body_json(self):
        n = int(self.headers.get("Content-Length") or 0)
        return json.loads(self.rfile.read(n) or b"{}") if 0 < n < 200000 else {}

    def send_file(self, it, inline=False):
        if it["kind"] == "doc":
            data, name = it["text"].replace("\n", "\r\n").encode("utf-8-sig"), it["name"] + ".txt"
        else:
            try:
                with open(blob_path(it), "rb") as f:
                    data = f.read()
            except OSError:
                return self.send_body("Plik zniknął", code=404)
            name = it["name"]
        ext = os.path.splitext(name)[1].lower()
        ctype = {".png": "image/png", ".jpg": "image/jpeg", ".jpeg": "image/jpeg", ".gif": "image/gif",
                 ".bmp": "image/bmp", ".webp": "image/webp"}.get(ext) if inline else None
        disp = ("inline" if ctype else "attachment") + "; filename*=UTF-8''" + urllib.parse.quote(name)
        self.send_body(data, ctype or "application/octet-stream", headers={"Content-Disposition": disp})

    def do_GET(self):
        u = urllib.parse.urlsplit(self.path)
        q = {k: v[0] for k, v in urllib.parse.parse_qs(u.query).items()}
        with lock:
            if u.path == "/":
                return self.send_body(PAGE)
            if u.path == "/nauczyciel":
                if q.get("k") != db["key"]:
                    return self.send_body("Brak dostępu", code=403)
                return self.send_body(teacher_page())
            if u.path == "/api/wynik":
                return self.json(self.result(q))
            if u.path.startswith("/s/"):
                tok = u.path[3:]
                it = next((x for x in db["items"].values() if x["link"] and x["link"] == tok and not hidden(x)), None)
                if not it:
                    return self.send_body(LINK_PAGE % ("Link nie działa", "<p>Właściciel wyłączył ten link albo usunął plik.</p>"), code=404)
                if q.get("pobierz"):
                    return self.send_file(it)
                body = ('<pre>%s</pre>' % html.escape(it["text"])) if it["kind"] == "doc" else \
                    '<p><a href="?pobierz=1">Pobierz plik %s</a></p>' % html.escape(it["name"])
                return self.send_body(LINK_PAGE % (html.escape(it["name"]), "<p class=o>Udostępnił(a): %s</p>%s" % (html.escape(uname(it["owner"])), body)))
            me = self.me()
            if u.path in ("/pobierz", "/podglad"):
                it = db["items"].get(q.get("id", ""))
                if not me or not it or not role(it, me) or it["kind"] == "folder":
                    return self.send_body("Brak dostępu", code=403)
                if u.path == "/pobierz" and me not in it["downloads"]:
                    it["downloads"].append(me)
                    save()
                return self.send_file(it, inline=u.path == "/podglad")
            if not me:
                return self.json({"login": True})
            if u.path == "/api/state":
                a = db["users"][me].get("quiz")
                return self.json({"me": me, "name": uname(me), "used": used(me), "quota": QUOTA,
                                  "users": sorted(({"id": k, "name": v["name"]} for k, v in db["users"].items() if k != me), key=lambda x: x["name"]),
                                  "quiz": [{"q": t, "a": opts} for t, opts, _ in QUIZ], "answers": a,
                                  "score": quiz_score(me)})
            if u.path == "/api/list":
                view, folder = q.get("view", "drive"), q.get("folder") or None
                items = list(db["items"].values())
                if view == "trash":
                    out = [x for x in items if x["owner"] == me and x.get("trashed")]
                    crumbs = []
                elif folder:
                    f = db["items"].get(folder)
                    if not f or not role(f, me) or hidden(f):
                        return self.json({"error": "Nie ma takiego folderu"})
                    out = [x for x in items if x.get("parent") == folder and not x.get("trashed") and role(x, me)]
                    crumbs = [{"id": x["id"], "name": x["name"]} for x in path_of(f) + [f] if role(x, me)]
                elif view == "shared":
                    out = [x for x in items if x["owner"] != me and not hidden(x) and
                           (me in x["shares"] or EVERYONE in x["shares"]) and not (parent_of(x) and role(parent_of(x), me))]
                    crumbs = []
                else:
                    out = [x for x in items if x["owner"] == me and not x.get("parent") and not x.get("trashed")]
                    crumbs = []
                out.sort(key=lambda x: (x["kind"] != "folder", norm(x["name"])))
                folders = [{"id": x["id"], "name": "/".join([a["name"] for a in path_of(x)] + [x["name"]])}
                           for x in items if x["kind"] == "folder" and x["owner"] == me and not hidden(x)]
                return self.json({"items": [brief(x, me) for x in out], "crumbs": crumbs,
                                  "folders": sorted(folders, key=lambda f: norm(f["name"]))})
            if u.path == "/api/item":
                it = db["items"].get(q.get("id", ""))
                r = role(it, me) if it else None
                if not r:
                    return self.json({"error": "Brak dostępu do tego pliku"})
                d = brief(it, me)
                d.update(text=it["text"] if it["kind"] == "doc" else "",
                         versions=[{"i": i, "t": v["t"], "by": uname(v["by"]) if v["by"] != "?" else "Ktoś"} for i, v in enumerate(it["versions"])],
                         mby=uname(it["mby"]) if it["mby"] != "?" else "Ktoś",
                         comments=[{"by": uname(c["by"]), "t": c["t"], "text": c["text"]} for c in it["comments"]],
                         shares=it["shares"] if r == "owner" else {}, link=it["link"] if r == "owner" else None)
                return self.json(d)
            if u.path == "/api/version":
                it = db["items"].get(q.get("id", ""))
                if not it or not role(it, me):
                    return self.json({"error": "Brak dostępu"})
                try:
                    return self.json({"text": it["versions"][int(q.get("i", -1))]["text"]})
                except (ValueError, IndexError):
                    return self.json({"error": "Nie ma takiej wersji"})
        return self.send_body("Nie ma", code=404)

    def result(self, q):
        """For the Check step on a student PC: every account used from this address since Prepare."""
        try:
            since = float(q.get("since") or 0)
        except ValueError:
            since = 0
        since = since or time.time() - 3 * 3600
        uids = [uid for uid, u in db["users"].items() if u["seen"].get(self.ip(), 0) >= since - 60]
        p, notes, bonus, quiz = merged(uids)
        if not uids:
            p, _, _ = points("")
            p = {k: False for k in p}
        poster = next((x for x in db["items"].values() if x.get("tag") == "poster"), None)
        return {"names": [uname(x) for x in uids], "points": [[k, bool(v)] for k, v in p.items()],
                "notes": notes, "bonus": bonus, "quiz": quiz, "quizMax": len(QUIZ),
                "poster": poster.get("sha", "") if poster else ""}

    def do_POST(self):
        u = urllib.parse.urlsplit(self.path)
        q = {k: v[0] for k, v in urllib.parse.parse_qs(u.query).items()}
        if u.path == "/api/upload":
            return self.upload(q)
        try:
            b = self.body_json()
        except ValueError:
            return self.json({}, 400)
        with lock:
            if u.path == "/api/login":
                name = re.sub(r"\s+", " ", str(b.get("name", ""))).strip()
                if len(name_key(name)) < 3 or len(words(name)) < 2:
                    return self.json({"error": "Wpisz imię i nazwisko"})
                uid = find_user(name, self.ip()) or new_user(name)
                tok = secrets.token_hex(12)
                db["sessions"][tok] = {"uid": uid, "ip": self.ip(), "t": time.time()}
                db["users"][uid]["seen"][self.ip()] = time.time()
                save()
                return self.json({"ok": uid}, headers={"Set-Cookie": "ck=%s; Path=/; Max-Age=28800; HttpOnly" % tok})
            if u.path == "/api/wyloguj-pc":      # Clean Up step: nobody stays signed in on this PC
                n = [t for t, s in db["sessions"].items() if s.get("ip") == self.ip()]
                for t in n:
                    del db["sessions"][t]
                save()
                return self.json({"ok": len(n)})
            if u.path == "/api/teacher":
                if b.get("k") != db["key"]:
                    return self.json({}, 403)
                return self.json(self.teacher(b))
            me = self.me()
            if not me:
                return self.json({"login": True})
            if u.path == "/api/logout":
                m = re.search(r"ck=([0-9a-f]+)", self.headers.get("Cookie", ""))
                db["sessions"].pop(m.group(1) if m else "", None)
                save()
                return self.json({"ok": 1}, headers={"Set-Cookie": "ck=; Path=/; Max-Age=0"})
            r = self.act(me, u.path, b)
            save()
            return self.json(r)

    def act(self, me, path, b):
        it = db["items"].get(str(b.get("id", "")))
        r = role(it, me) if it else None
        name = re.sub(r"[\\/\r\n\t]+", " ", str(b.get("name", ""))).strip()[:80]
        if path == "/api/new":
            parent = b.get("parent") or None
            if parent:
                pf = db["items"].get(parent)
                if not pf or pf["kind"] != "folder" or ROLES.get(role(pf, me) or "", 0) < 3:
                    return {"error": "Nie możesz tu niczego dodać"}
            if not name:
                return {"error": "Wpisz nazwę"}
            kind = "folder" if b.get("kind") == "folder" else "doc"
            x = add_item(me if not parent else db["items"][parent]["owner"], kind, name, parent)
            if parent and x["owner"] != me:
                x["mby"] = me
            return {"ok": x["id"]}
        if path == "/api/quiz":
            a = b.get("answers")
            u = db["users"][me]
            if u.get("quiz"):
                return {"error": "Quiz już wysłany"}
            if not isinstance(a, list) or len(a) != len(QUIZ) or any(not isinstance(x, int) for x in a):
                return {"error": "Odpowiedz na wszystkie pytania"}
            u["quiz"] = a
            return {"ok": quiz_score(me)}
        if not r:
            return {"error": "Brak dostępu do tego pliku"}
        if path == "/api/save":
            if ROLES[r] < 3 or it["kind"] != "doc":
                return {"error": "Możesz tylko oglądać ten dokument"}
            text = str(b.get("text", ""))[:100000]
            if text == it["text"]:
                return {"ok": it["modified"]}
            now = time.time()
            if it["mby"] != me or now - it["modified"] > 60 or not it["versions"]:
                it["versions"].append({"t": it["modified"], "by": it["mby"], "text": it["text"]})
                it["versions"] = it["versions"][-40:]
            it.update(text=text, modified=now, mby=me, size=len(text.encode()))
            if it["owner"] != me:
                it.setdefault("eby", [])
                if me not in it["eby"]:
                    it["eby"].append(me)
            return {"ok": now}
        if path == "/api/revert":
            if ROLES[r] < 3:
                return {"error": "Możesz tylko oglądać ten dokument"}
            try:
                v = it["versions"][int(b.get("i"))]
            except (TypeError, ValueError, IndexError):
                return {"error": "Nie ma takiej wersji"}
            it["versions"].append({"t": it["modified"], "by": it["mby"], "text": it["text"]})
            it.update(text=v["text"], modified=time.time(), mby=me, size=len(v["text"].encode()))
            return {"ok": 1, "text": v["text"]}
        if path == "/api/comment":
            if ROLES[r] < 2:
                return {"error": "Możesz tylko oglądać ten dokument"}
            t = str(b.get("text", "")).strip()[:1000]
            if not t:
                return {"error": "Wpisz komentarz"}
            it["comments"].append({"by": me, "t": time.time(), "text": t})
            return {"ok": 1}
        if r != "owner" and not (path == "/api/rename" and ROLES[r] >= 3):
            return {"error": "To nie jest Twój plik: tylko właściciel może to zrobić"}
        if path == "/api/rename":
            if not name:
                return {"error": "Wpisz nazwę"}
            it["name"] = name
            return {"ok": 1}
        if path == "/api/move":
            dest = b.get("parent") or None
            if dest:
                d = db["items"].get(dest)
                if not d or d["kind"] != "folder" or d["owner"] != me or d is it or d in descendants(it):
                    return {"error": "Tu nie można przenieść"}
            it["parent"] = dest
            return {"ok": 1}
        if path == "/api/trash":
            it["trashed"] = time.time()
            return {"ok": 1}
        if path == "/api/restore":
            it["trashed"] = None
            p = parent_of(it)
            if it.get("parent") and (not p or hidden(p)):
                it["parent"] = None
            return {"ok": 1}
        if path == "/api/purge":
            for x in descendants(it) + [it]:
                if x["kind"] == "file":
                    try:
                        os.remove(blob_path(x))
                    except OSError:
                        pass
                db["items"].pop(x["id"], None)
            return {"ok": 1}
        if path == "/api/share":
            sh = b.get("users") or {}
            it["shares"] = {k: v for k, v in sh.items() if k in db["users"] and k != me and v in ("view", "comment", "edit")}
            if b.get("link") and not it["link"]:
                it["link"] = secrets.token_urlsafe(6)
            elif not b.get("link"):
                it["link"] = None
            return {"ok": 1, "link": it["link"]}
        return {"error": "Nieznane polecenie"}

    def upload(self, q):
        n = int(self.headers.get("Content-Length") or 0)
        if n > MAX_FILE:
            self.close_connection = True
            return self.json({"error": "Plik jest za duży (najwyżej 25 MB)"})
        data = self.rfile.read(n) if n else b""
        with lock:
            me = self.me()
            if not me:
                return self.json({"login": True})
            name = re.sub(r"[\\/\r\n\t]+", " ", q.get("name", "")).strip()[:80] or "plik"
            parent = q.get("parent") or None
            owner = me
            if parent:
                pf = db["items"].get(parent)
                if not pf or pf["kind"] != "folder" or ROLES.get(role(pf, me) or "", 0) < 3:
                    return self.json({"error": "Nie możesz tu niczego dodać"})
                owner = pf["owner"]
            if used(owner) + len(data) > QUOTA:
                return self.json({"error": "Brak miejsca w chmurze (100 MB). Usuń coś z kosza."})
            it = add_item(owner, "file", name, parent, size=len(data), sha=hashlib.sha256(data).hexdigest()[:16], uploader=me)
            it["size"] = len(data)
            os.makedirs(BLOBS, exist_ok=True)
            with open(blob_path(it), "wb") as f:
                f.write(data)
            save()
            return self.json({"ok": it["id"]})

    def teacher(self, b):
        a = b.get("act")
        if a == "logout":
            n = len(db["sessions"])
            db["sessions"] = {}
        elif a == "delete":
            uid = str(b.get("uid", ""))
            n = int(uid in db["users"])
            self.remove_user(uid)
        elif a == "reset":
            n = len(db["users"])
            for uid in list(db["users"]):
                self.remove_user(uid)
            for it in db["items"].values():
                it["comments"], it["downloads"] = [], []
                if it.get("tag") in ("texts", "survey"):
                    it.update(text=TEXTS if it["tag"] == "texts" else SURVEY, versions=[], eby=[])
            db["sessions"] = {}
        else:
            return {"error": "?"}
        save()
        return {"ok": n}

    @staticmethod
    def remove_user(uid):
        for x in [x for x in db["items"].values() if x["owner"] == uid]:
            if x["kind"] == "file":
                try:
                    os.remove(blob_path(x))
                except OSError:
                    pass
            db["items"].pop(x["id"], None)
        for x in db["items"].values():
            x["shares"].pop(uid, None)
        db["users"].pop(uid, None)
        db["sessions"] = {t: s for t, s in db["sessions"].items() if s.get("uid") != uid}


def teacher_page():
    rows = []
    heads = None
    for uid, u in sorted(db["users"].items(), key=lambda x: norm(x[1]["name"])):
        p, notes, bonus = points(uid)
        heads = heads or list(p)
        ip = max(u["seen"], key=u["seen"].get) if u["seen"] else ""
        cells = "".join('<td class="%s" title="%s">%s</td>' % ("ok" if v else "no", html.escape(k), "✓" if v else "·") for k, v in p.items())
        qs = quiz_score(uid)
        rows.append('<tr><td><b>%s</b><br><small>%s</small></td>%s<td><b>%d/%d</b>%s</td><td>%s</td><td style="text-align:left;font-size:12px">%s</td>'
                    '<td><button onclick="if(confirm(\'Usunąć konto %s i jego pliki?\'))act(\'delete\',\'%s\')">Usuń</button></td></tr>' % (
                        html.escape(u["name"]), html.escape(ip), cells, sum(p.values()), len(p), " +1" if bonus else "",
                        "%d/%d" % (qs, len(QUIZ)) if qs is not None else "–", html.escape(", ".join(notes)),
                        html.escape(u["name"]).replace("'", ""), uid))
    if heads is None:
        heads = list(points("")[0])
    th = "".join("<th title='%s'>%s</th>" % (html.escape(k), k.split()[0]) for k in heads)
    legend = "".join("<li>%s</li>" % html.escape(k.split(" ", 1)[1]) for k in heads)
    key = "".join("<li>%s: <b>%s</b></li>" % (html.escape(t), html.escape(o[a])) for t, o, a in QUIZ)
    survey = next((x for x in db["items"].values() if x.get("tag") == "survey"), None)
    comments = "".join("<li><b>%s</b>: %s</li>" % (html.escape(uname(c["by"])), html.escape(c["text"])) for c in (survey["comments"] if survey else []))
    return TEACHER_PAGE % {"n": len(db["users"]), "th": th, "rows": "".join(rows) or '<tr><td colspan="16">Nikt się jeszcze nie zalogował.</td></tr>',
                           "legend": legend, "key": key, "k": db["key"], "comments": comments or "<li>Brak.</li>"}


TEACHER_PAGE = """<!doctype html><html lang="pl"><head><meta charset="utf-8"><title>Chmura klasy: nauczyciel</title>
<meta http-equiv="refresh" content="10"><style>
body{font:15px Arial,sans-serif;margin:20px;color:#222}table{border-collapse:collapse}td,th{border:1px solid #ccc;padding:5px 8px;text-align:center}
td:first-child{text-align:left}td small{color:#777}.ok{background:#c8e6c9}.no{background:#fafafa;color:#bbb}button{font:inherit;padding:6px 12px;margin-right:8px}
.hint{color:#777;font-size:13px}</style></head><body><h2>Chmura klasy: nauczyciel</h2>
<p>Uczniów: %(n)s. Strona odświeża się co 10 s. Wynik do dziennika daje przycisk Check w panelu.</p>
<p><button onclick="act('logout')">Wyloguj wszystkich</button>
<button onclick="if(confirm('Usunąć wszystkich uczniów i ich pliki? Pliki nauczyciela zostają.'))act('reset')">Wyczyść chmurę (nowa klasa)</button></p>
<table><tr><th>Uczeń</th>%(th)s<th>Razem</th><th>Quiz</th><th>Uwagi</th><th></th></tr>%(rows)s</table>
<ol class="hint">%(legend)s</ol><p class="hint">+1: zadanie dla chętnych (przysłowie).</p>
<details><summary>Ankieta klasy: komentarze</summary><ul>%(comments)s</ul></details>
<details><summary>Odpowiedzi quizu (nie pokazuj na projektorze)</summary><ol>%(key)s</ol></details>
<script>function act(a,uid){fetch('/api/teacher',{method:'POST',body:JSON.stringify({k:'%(k)s',act:a,uid:uid})}).then(r=>r.json()).then(j=>{alert(a=='logout'?'Wylogowano: '+j.ok:'Gotowe');location.reload()})}</script>
</body></html>"""

LINK_PAGE = """<!doctype html><html lang="pl"><head><meta charset="utf-8"><title>Chmura klasy</title><style>
body{font:16px Arial,sans-serif;margin:30px auto;max-width:760px;color:#222}pre{white-space:pre-wrap;font:16px Arial,sans-serif;background:#f6f8fc;padding:18px;border-radius:8px}
.o{color:#666}</style></head><body><h2>%s</h2>%s</body></html>"""

PAGE = r"""<!doctype html><html lang="pl"><head><meta charset="utf-8"><title>Chmura klasy</title><style>
*{box-sizing:border-box}body{margin:0;font:15px Arial,sans-serif;color:#202124;background:#f8fafd}
header{display:flex;align-items:center;gap:14px;padding:10px 18px;background:#fff;border-bottom:1px solid #e0e0e0;height:56px}
header h1{font-size:21px;margin:0;color:#1a73e8;font-weight:normal}header h1 b{color:#202124}header .me{margin-left:auto;color:#555}
header button{border:1px solid #ccc;background:#fff;border-radius:16px;padding:6px 12px;cursor:pointer;font:inherit}
main{display:flex;height:calc(100vh - 56px)}nav{width:230px;padding:12px;flex:none}
nav button{display:block;width:100%;text-align:left;border:0;background:none;padding:10px 16px;border-radius:20px;font:inherit;cursor:pointer;margin-bottom:2px}
nav button:hover{background:#eceff3}nav button.on{background:#c2e7ff;font-weight:bold}
nav .new{background:#fff;box-shadow:0 1px 3px #0003;border-radius:16px;padding:16px 22px;margin-bottom:14px;width:auto;font-weight:bold}
.quota{margin:20px 16px;font-size:12px;color:#555}.bar{height:4px;background:#ddd;border-radius:2px;margin-bottom:5px}.bar i{display:block;height:4px;background:#1a73e8;border-radius:2px}
#view{flex:1;background:#fff;border-radius:16px 0 0 0;padding:18px 24px;overflow:auto}
.crumbs{font-size:20px;margin-bottom:14px}.crumbs a{color:#202124;cursor:pointer;text-decoration:none}.crumbs a:hover{text-decoration:underline}
table{width:100%;border-collapse:collapse}td,th{padding:9px 8px;border-bottom:1px solid #eee;text-align:left}th{font-weight:normal;color:#555;font-size:13px}
tr.row:hover{background:#f1f3f4}td.n{cursor:pointer}td.n span{margin-right:10px}.acts button{border:0;background:none;cursor:pointer;color:#1a73e8;font:inherit;padding:3px 6px}
.acts button:hover{text-decoration:underline}.empty{color:#777;padding:30px;text-align:center}
.menu{position:absolute;background:#fff;box-shadow:0 2px 10px #0004;border-radius:8px;padding:6px 0;z-index:5}.menu button{display:block;border:0;background:none;padding:9px 22px;width:100%;text-align:left;font:inherit;cursor:pointer}.menu button:hover{background:#f1f3f4}
.dlg{position:fixed;inset:0;background:#0006;display:flex;align-items:center;justify-content:center;z-index:9}.dlg>div{background:#fff;border-radius:12px;padding:22px 26px;min-width:420px;max-width:640px;max-height:90vh;overflow:auto}
.dlg h3{margin-top:0}.dlg input[type=text],.dlg select{font:inherit;padding:8px;width:100%;margin:6px 0}.dlg .b{text-align:right;margin-top:16px}
.btn{background:#1a73e8;color:#fff;border:0;border-radius:18px;padding:8px 16px;font:inherit;cursor:pointer;margin-left:6px;white-space:nowrap}.btn.g{background:#fff;color:#1a73e8;border:1px solid #ccc}
.err{color:#c5221f;margin-top:8px}.ok{color:#188038}
.sh{display:flex;align-items:center;gap:8px;margin:4px 0}.sh span{flex:1}.sh select{width:auto;margin:0}
.ed{display:flex;gap:16px;height:100%}.ed .doc{flex:1;display:flex;flex-direction:column}.ed textarea{flex:1;font:16px/1.5 Arial,sans-serif;padding:24px 32px;border:1px solid #ddd;border-radius:6px;resize:none;background:#fff}
.ed textarea[readonly]{background:#f8f9fa}.ed .top{display:flex;align-items:center;gap:8px;margin-bottom:10px}.ed .top h2{margin:0;font-size:20px;font-weight:normal;flex:1;min-width:0;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}.ed .top .btn{margin-left:0}
.ed .side{width:300px;border-left:1px solid #eee;padding-left:14px;overflow:auto}.side h4{margin:6px 0 10px}.side .c{background:#f8f9fa;border-radius:8px;padding:8px 10px;margin-bottom:8px;font-size:14px;white-space:pre-wrap}
.side .c b{display:block;font-size:12px;color:#555;margin-bottom:3px}.side textarea{width:100%;font:inherit;padding:6px;height:60px}.st{color:#777;font-size:13px}
.v{padding:8px;border-radius:6px;cursor:pointer;font-size:14px}.v:hover{background:#f1f3f4}.v.on{background:#e8f0fe}
.login{max-width:420px;margin:12vh auto;background:#fff;padding:36px;border-radius:12px;box-shadow:0 1px 4px #0002;text-align:center}
.login input{font:inherit;font-size:18px;padding:10px;width:100%;margin:16px 0}.q{margin-bottom:18px}.q label{display:block;padding:4px 0;cursor:pointer}
img.pv{max-width:100%;max-height:70vh;border:1px solid #ddd}
</style></head><body><div id="app"></div><script>
const $=s=>document.querySelector(s);const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
let S=null,V='drive',FOLDER=null,L=null,DOC=null,saveT=null,dirty=false;
async function api(p,b){const r=await fetch(p,b===undefined?{}:{method:'POST',body:JSON.stringify(b)});const j=await r.json();if(j.login&&p!='/api/login'){S=null;loginView();throw 'login'}return j}
const ICON={folder:'📁',doc:'📄',file:'📎'};
function when(t){const d=new Date(t*1000),n=new Date();return d.toDateString()==n.toDateString()?d.toTimeString().slice(0,5):d.toLocaleDateString('pl-PL')}
function size(n){return n<1024?n+' B':n<1048576?(n/1024).toFixed(0)+' KB':(n/1048576).toFixed(1)+' MB'}
function loginView(){$('#app').innerHTML=`<div class="login"><h1 style="color:#1a73e8;font-weight:normal">☁ Chmura klasy</h1>
 <div>Zaloguj się</div><input id="nm" placeholder="Imię i nazwisko" autofocus><button class="btn" onclick="login()">Dalej</button><div class="err" id="le"></div></div>`;
 $('#nm').onkeydown=e=>{if(e.key=='Enter')login()}}
async function login(){const j=await api('/api/login',{name:$('#nm').value});if(j.error){$('#le').textContent=j.error;return}start()}
async function logout(){await flush();await api('/api/logout',{});S=null;loginView()}
async function start(){try{S=await api('/api/state')}catch(e){return}
 $('#app').innerHTML=`<header><h1>☁ <b>Chmura</b> klasy</h1><span class="me">${esc(S.name)}</span><button onclick="logout()">Wyloguj</button></header>
 <main><nav><button class="new" onclick="newMenu(event)">＋ Nowy</button>
 <button data-v="drive" onclick="go('drive')">💾 Mój dysk</button><button data-v="shared" onclick="go('shared')">👥 Udostępnione dla mnie</button>
 <button data-v="trash" onclick="go('trash')">🗑 Kosz</button><button data-v="quiz" onclick="go('quiz')">✎ Quiz</button>
 <div class="quota"><div class="bar"><i id="qb"></i></div><span id="qt"></span></div></nav><div id="view"></div></main>
 <input type="file" id="up" multiple style="display:none" onchange="upload(this.files)">`;go('drive')}
function quota(){$('#qb').style.width=Math.min(100,S.used/S.quota*100).toFixed(1)+'%';$('#qt').textContent='Wykorzystano '+size(S.used)+' z 100 MB'}
async function go(v,f){await flush();V=v;FOLDER=f||null;DOC=null;document.querySelectorAll('nav button[data-v]').forEach(b=>b.classList.toggle('on',b.dataset.v==v));
 if(v=='quiz')return quiz();S=await api('/api/state');quota();L=await api('/api/list?view='+v+(FOLDER?'&folder='+FOLDER:''));if(L.error){alert(L.error);return go('drive')}list()}
function list(){const t={drive:'Mój dysk',shared:'Udostępnione dla mnie',trash:'Kosz'}[V];
 let cr=`<a onclick="go('${V}')">${t}</a>`+L.crumbs.map(c=>` › <a onclick="go('${V}','${c.id}')">${esc(c.name)}</a>`).join('');
 const rows=L.items.map(x=>`<tr class="row"><td class="n" onclick="open1('${x.id}')"><span>${ICON[x.kind]}</span>${esc(x.name)}${x.shared?' <span title="Udostępniony">👥</span>':''}</td>
  <td>${x.owner==S.me?'ja':esc(x.ownerName)}</td><td>${when(x.modified)}</td><td>${x.kind=='folder'?'—':size(x.size)}</td><td class="acts">${acts(x)}</td></tr>`).join('');
 $('#view').innerHTML=`<div class="crumbs">${cr}</div>${V=='trash'?'<p class="st">Pliki w koszu możesz przywrócić albo usunąć na zawsze.</p>':''}
 <table><tr><th>Nazwa</th><th>Właściciel</th><th>Zmieniono</th><th>Rozmiar</th><th></th></tr>${rows}</table>${L.items.length?'':'<div class="empty">Tu nic nie ma</div>'}`}
function acts(x){if(V=='trash')return `<button onclick="act('restore','${x.id}')">Przywróć</button><button onclick="if(confirm('Usunąć na zawsze?'))act('purge','${x.id}')">Usuń na zawsze</button>`;
 let a='';if(x.kind!='folder')a+=`<button onclick="location='/pobierz?id=${x.id}'">Pobierz</button>`;
 if(x.role=='owner')a+=`<button onclick="share('${x.id}')">Udostępnij</button><button onclick="rename('${x.id}')">Zmień nazwę</button><button onclick="move('${x.id}')">Przenieś</button><button onclick="act('trash','${x.id}')">Usuń</button>`;
 else if(x.role=='edit')a+=`<button onclick="rename('${x.id}')">Zmień nazwę</button>`;return a}
async function act(a,id,extra){const j=await api('/api/'+a,Object.assign({id:id},extra||{}));if(j.error)alert(j.error);return go(V,FOLDER)}
function open1(id){const x=L.items.find(i=>i.id==id);if(V=='trash'){alert('Najpierw przywróć plik z kosza.');return}
 if(x.kind=='folder')return go(V,id);if(x.kind=='doc')return openDoc(id);
 if(x.image)return dlg(`<h3>${esc(x.name)}</h3><img class="pv" src="/podglad?id=${id}"><div class="b"><button class="btn g" onclick="location='/pobierz?id=${id}'">Pobierz</button><button class="btn" onclick="closeDlg()">Zamknij</button></div>`);
 location='/pobierz?id='+id}
function dlg(h){closeDlg();const d=document.createElement('div');d.className='dlg';d.innerHTML='<div>'+h+'</div>';d.onclick=e=>{if(e.target==d)closeDlg()};document.body.appendChild(d);const i=d.querySelector('input[type=text]');if(i){i.focus();i.select()}}
function closeDlg(){document.querySelectorAll('.dlg,.menu').forEach(d=>d.remove())}
function ask(title,val,fn){dlg(`<h3>${title}</h3><input type="text" id="dv" value="${esc(val)}"><div class="err" id="de"></div><div class="b"><button class="btn g" onclick="closeDlg()">Anuluj</button><button class="btn" id="dok">OK</button></div>`);
 const ok=async()=>{const e=await fn($('#dv').value);if(e){$('#de').textContent=e}else closeDlg()};$('#dok').onclick=ok;$('#dv').onkeydown=e=>{if(e.key=='Enter')ok()}}
function newMenu(e){closeDlg();if(V=='trash'||V=='quiz'||(V=='shared'&&!FOLDER)){V='drive';FOLDER=null}
 const m=document.createElement('div');m.className='menu';m.style.left=e.clientX+'px';m.style.top=e.clientY+'px';
 m.innerHTML=`<button onclick="mk('folder')">📁 Nowy folder</button><button onclick="mk('doc')">📄 Nowy dokument</button><button onclick="closeDlg();$('#up').click()">⬆ Wgraj plik</button>`;
 document.body.appendChild(m);setTimeout(()=>document.addEventListener('click',function h(ev){if(!m.contains(ev.target)){m.remove();document.removeEventListener('click',h)}}),0)}
function mk(kind){ask(kind=='folder'?'Nowy folder':'Nowy dokument',kind=='folder'?'Nowy folder':'Dokument bez tytułu',async n=>{
 const j=await api('/api/new',{kind:kind,name:n,parent:FOLDER});if(j.error)return j.error;if(kind=='doc'){closeDlg();openDoc(j.ok)}else go(V=='quiz'?'drive':V,FOLDER)})}
async function upload(files){for(const f of files){if(f.size>25*1048576){alert(f.name+': plik jest za duży (najwyżej 25 MB)');continue}
 $('#view').insertAdjacentHTML('afterbegin',`<p class="st" id="upst">Wgrywanie: ${esc(f.name)}…</p>`);
 const r=await fetch('/api/upload?name='+encodeURIComponent(f.name)+(FOLDER?'&parent='+FOLDER:''),{method:'POST',body:f});const j=await r.json();if(j.error)alert(j.error)}
 $('#up').value='';go(V=='quiz'||V=='trash'?'drive':V,FOLDER)}
function rename(id){const x=L.items.find(i=>i.id==id);ask('Zmień nazwę',x.name,async n=>{const j=await api('/api/rename',{id:id,name:n});if(j.error)return j.error;go(V,FOLDER)})}
function move(id){const x=L.items.find(i=>i.id==id);const opts=['<option value="">Mój dysk</option>'].concat(L.folders.filter(f=>f.id!=id).map(f=>`<option value="${f.id}"${f.id==x.parent?' selected':''}>${esc(f.name)}</option>`)).join('');
 dlg(`<h3>Przenieś „${esc(x.name)}” do</h3><select id="mv">${opts}</select><div class="b"><button class="btn g" onclick="closeDlg()">Anuluj</button><button class="btn" onclick="closeDlg();act('move','${id}',{parent:$('#mv').value})">Przenieś</button></div>`);$('#mv').value=x.parent||''}
async function share(id){const it=await api('/api/item?id='+id);
 const role=u=>`<select data-u="${u.id}"><option value="">—</option>${['view','comment','edit'].map(r=>`<option value="${r}"${it.shares[u.id]==r?' selected':''}>${{view:'Może wyświetlać',comment:'Może komentować',edit:'Może edytować'}[r]}</option>`).join('')}</select>`;
 dlg(`<h3>Udostępnij „${esc(it.name)}”</h3><input type="text" id="sf" placeholder="Szukaj osoby…" oninput="document.querySelectorAll('.sh').forEach(r=>r.style.display=r.dataset.n.includes(this.value.toLowerCase())?'':'none')">
 <div style="max-height:300px;overflow:auto">${S.users.map(u=>`<div class="sh" data-n="${esc(u.name.toLowerCase())}"><span>${esc(u.name)}</span>${role(u)}</div>`).join('')||'<p class="st">Nikt inny jeszcze się nie zalogował.</p>'}</div>
 <h4>Link</h4><label><input type="checkbox" id="sl"${it.link?' checked':''}> Każdy, kto ma link, może wyświetlać</label><div id="lk" class="st">${it.link?esc(location.origin+'/s/'+it.link):''}</div>
 <div class="err" id="se"></div><div class="b"><button class="btn g" onclick="closeDlg()">Anuluj</button><button class="btn" id="sok">Gotowe</button></div>`);
 $('#sok').onclick=async()=>{const users={};document.querySelectorAll('select[data-u]').forEach(s=>{if(s.value)users[s.dataset.u]=s.value});
  const j=await api('/api/share',{id:id,users:users,link:$('#sl').checked});if(j.error){$('#se').textContent=j.error;return}
  if(j.link&&!it.link){$('#lk').innerHTML='Link: <b>'+esc(location.origin+'/s/'+j.link)+'</b>';it.link=j.link;$('#sok').textContent='Zamknij';$('#sok').onclick=()=>{closeDlg();go(V,FOLDER)};return}
  closeDlg();if(DOC)openDoc(DOC.id);else go(V,FOLDER)}}
async function openDoc(id){await flush();const d=await api('/api/item?id='+id);if(d.error){alert(d.error);return}DOC=d;dirty=false;
 const ro=!['owner','edit'].includes(d.role);const canC=d.role!='view';
 $('#view').innerHTML=`<div class="ed"><div class="doc"><div class="top"><button class="btn g" onclick="go(V,FOLDER)">← Wróć</button><h2>📄 ${esc(d.name)}</h2>
 <span class="st" id="sv">${ro?'Tylko do odczytu ('+(d.role=='comment'?'możesz komentować':'możesz wyświetlać')+')':''}</span>
 ${d.role=='owner'?`<button class="btn" onclick="share('${id}')">Udostępnij</button>`:''}<button class="btn g" onclick="location='/pobierz?id=${id}'">Pobierz</button>
 <button class="btn g" onclick="side('c')">Komentarze (${d.comments.length})</button><button class="btn g" onclick="side('v')">Historia wersji</button></div>
 <textarea id="tx" ${ro?'readonly':''}>${esc(d.text)}</textarea></div><div class="side" id="sd"></div></div>`;
 $('#tx').oninput=()=>{dirty=true;$('#sv').textContent='Zapisywanie…';clearTimeout(saveT);saveT=setTimeout(flush,1200)};side(d.comments.length?'c':'')}
async function flush(){clearTimeout(saveT);if(!DOC||!dirty||!$('#tx'))return;dirty=false;const j=await api('/api/save',{id:DOC.id,text:$('#tx').value});
 if($('#sv'))$('#sv').textContent=j.error?j.error:'Zapisano w chmurze'}
function side(w){const d=DOC,sd=$('#sd');if(!w){sd.style.display='none';return}sd.style.display='';
 if(w=='c'){sd.innerHTML=`<h4>Komentarze</h4>${d.comments.map(c=>`<div class="c"><b>${esc(c.by)} · ${when(c.t)}</b>${esc(c.text)}</div>`).join('')||'<p class="st">Brak komentarzy.</p>'}
  ${d.role!='view'?'<textarea id="ct" placeholder="Dodaj komentarz…"></textarea><button class="btn" onclick="comment()">Dodaj</button>':'<p class="st">Nie możesz komentować tego dokumentu.</p>'}`}
 else{sd.innerHTML=`<h4>Historia wersji</h4><div class="v on" onclick="showV(-1,this)"><b>Bieżąca wersja</b><br><span class="st">${when(d.modified)} · ${esc(d.mby)}</span></div>
  ${d.versions.slice().reverse().map(v=>`<div class="v" onclick="showV(${v.i},this)">${new Date(v.t*1000).toLocaleString('pl-PL')}<br><span class="st">${esc(v.by)}</span></div>`).join('')}<div id="vb"></div>`}}
async function comment(){const j=await api('/api/comment',{id:DOC.id,text:$('#ct').value});if(j.error){alert(j.error);return}openDoc(DOC.id).then(()=>side('c'))}
async function showV(i,el){await flush();document.querySelectorAll('.v').forEach(v=>v.classList.remove('on'));el.classList.add('on');
 if(i<0){$('#tx').value=DOC.text;$('#tx').readOnly=!['owner','edit'].includes(DOC.role);$('#vb').innerHTML='';return}
 const j=await api('/api/version?id='+DOC.id+'&i='+i);$('#tx').value=j.text;$('#tx').readOnly=true;
 $('#vb').innerHTML=['owner','edit'].includes(DOC.role)?`<p class="st">Oglądasz starą wersję.</p><button class="btn" onclick="revert(${i})">Przywróć tę wersję</button>`:''}
async function revert(i){const j=await api('/api/revert',{id:DOC.id,i:i});if(j.error){alert(j.error);return}await openDoc(DOC.id);side('v');$('#sv').textContent='Przywrócono wersję'}
async function quiz(){S=await api('/api/state');DOC=null;
 if(S.answers){$('#view').innerHTML=`<h2>Quiz</h2><p class="ok" style="font-size:20px">Quiz wysłany. Wynik: <b>${S.score}/${S.quiz.length}</b></p>`;return}
 $('#view').innerHTML=`<h2>Quiz</h2>${S.quiz.map((q,i)=>`<div class="q"><b>${i+1}. ${esc(q.q)}</b>${q.a.map((a,k)=>`<label><input type="radio" name="q${i}" value="${k}"> ${'ABC'[k]}) ${esc(a)}</label>`).join('')}</div>`).join('')}
 <button class="btn" onclick="sendQ()">Wyślij odpowiedzi</button><div class="err" id="qe"></div>`}
async function sendQ(){const a=S.quiz.map((q,i)=>{const c=document.querySelector(`input[name=q${i}]:checked`);return c?+c.value:null});
 if(a.includes(null)){$('#qe').textContent='Odpowiedz na wszystkie pytania.';return}if(!confirm('Wysłać? Potem nie można zmienić odpowiedzi.'))return;
 const j=await api('/api/quiz',{answers:a});if(j.error){$('#qe').textContent=j.error;return}quiz()}
window.addEventListener('beforeunload',()=>{if(dirty&&DOC)navigator.sendBeacon('/api/save',JSON.stringify({id:DOC.id,text:$('#tx').value}))});
setInterval(async()=>{if(DOC&&!dirty&&document.activeElement!=$('#tx')&&!document.querySelector('.dlg')&&$('#tx')&&!$('#tx').readOnly==['owner','edit'].includes(DOC.role)){
 const d=await api('/api/item?id='+DOC.id);if(!d.error&&d.text!=DOC.text&&!dirty){DOC=d;$('#tx').value=d.text}}},5000);
start();
</script></body></html>"""


if __name__ == "__main__":
    os.makedirs(BLOBS, exist_ok=True)
    with lock:
        setup_teacher()
        save()
    print("Chmura klasy: http://<ten Mac>:%d" % PORT)
    print("Nauczyciel:   http://localhost:%d/nauczyciel?k=%s" % (PORT, db["key"]), flush=True)
    ThreadingHTTPServer(("", PORT), H).serve_forever()
