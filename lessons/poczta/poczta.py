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
    if addr in FAKE:
        return FAKE[addr]
    x = next((x for x in SET if x["frm"] == addr), None)
    if x:
        return x["name"]
    u = user(addr)
    return u["name"] if u else addr


def visible(m, me):
    """What this user may see of a message: UDW only for the sender (and the teacher page)."""
    v = dict(m)
    if m["from"] != me:
        v["bcc"] = [me] if me in m["bcc"] else []
    if m.get("quiz"):
        v["to"], v["bcc"] = [me], []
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


# ------------------------------------------------------------------ test "Phishing czy nie?" (10 mails)
# One try per mail. Phishing verdict needs the clues; a wrong clue costs a point, a click
# on a phishing link or attachment costs 3. Answers are shown only after the teacher's "reveal".
CLUES = {
    "A": "Adres nadawcy nie pasuje do firmy lub szkoły",
    "B": "Link prowadzi na podrobioną stronę",
    "C": "Pośpiech, straszenie, groźba blokady",
    "D": "Prośba o hasło, login lub dane karty",
    "E": "Niebezpieczny załącznik",
    "F": "Nagroda za darmo lub za grosze",
    "G": "Prośba o małą dopłatę",
}
SET = [
    {"key": "inpost_ok", "frm": "powiadomienia@inpost.pl", "name": "InPost", "phish": False,
     "subject": "Twoja paczka czeka w Paczkomacie WAW21M",
     "body": "Cześć!\n\nTwoja paczka od nadawcy Zalando czeka w Paczkomacie WAW21M (ul. Wolska 12).\n\nKod odbioru: 482913\nPaczka czeka do: 28.11, godz. 14:32\n\nKod odbioru znajdziesz też w aplikacji InPost Mobile.\nPamiętaj: InPost nigdy nie prosi o dopłaty przez SMS ani e-mail.\n\nZespół InPost",
     "why": "Adres inpost.pl jest prawdziwy, nie ma linku do płacenia, nikt nie prosi o hasło ani pieniądze."},
    {"key": "inpost_fake", "frm": "powiadomienia@inpost-pl.com", "name": "InPost", "phish": True,
     "subject": "Przesyłka wstrzymana: brak opłaty 1,99 zł",
     "body": "Dzień dobry,\n\nTwoja przesyłka nr 6200 4417 8826 została wstrzymana w sortowni z powodu niepełnej opłaty za doręczenie (1,99 zł).\n\nOpłać różnicę w ciągu 12 godzin, w przeciwnym razie paczka wróci do nadawcy:\n[[LINK]]\n\nZespół InPost",
     "link": "https://inpost-pl.com/doplata/62004417", "clues": ["A", "B", "C", "G"],
     "why": "Domena inpost-pl.com to nie inpost.pl. Mała kwota 1,99 zł ma uśpić czujność: na stronie oszust zabiera dane karty."},
    {"key": "biblioteka", "frm": "biblioteka@klasa.lab", "name": "Biblioteka szkolna", "phish": False,
     "subject": "Przypomnienie: zwrot książki do 29 listopada",
     "body": "Dzień dobry,\n\nprzypominamy, że termin zwrotu książki „Lalka” (B. Prus) mija 29 listopada.\nSwoje wypożyczenia sprawdzisz w katalogu biblioteki:\n[[LINK]]\n\nJeśli potrzebujesz więcej czasu, przyjdź do biblioteki: przedłużymy termin.\n\nPani Ewa, biblioteka szkolna",
     "link": "https://biblioteka.klasa.lab/moje-wypozyczenia",
     "why": "Nadawca i link są z domeny szkoły klasa.lab. Nikt nie straszy i nie prosi o hasło ani pieniądze."},
    {"key": "vinted", "frm": "wyplaty.vinted@gmail.com", "name": "Vinted", "phish": True,
     "subject": "Kupujący opłacił „Bluza Nike szara M”: odbierz 89 zł",
     "body": "Gratulacje, Twój przedmiot został sprzedany!\n\nKupujący: ola_2009\nKwota: 89,00 zł\n\nŚrodki są gotowe do wypłaty. Aby je otrzymać, potwierdź kartę, na którą mamy przelać pieniądze (numer karty, data ważności i kod CVC):\n[[LINK]]\n\nZespół Vinted",
     "link": "https://vinted.pl.bezpieczna-wyplata.com/odbierz", "clues": ["A", "B", "D"],
     "why": "Firma nie pisze z gmail.com. W linku prawdziwa domena to bezpieczna-wyplata.com, a nie vinted.pl. Do OTRZYMANIA pieniędzy nikt nie potrzebuje kodu CVC."},
    {"key": "steam", "frm": "support@steamcommunlty.com", "name": "Steam Support", "phish": True,
     "subject": "Twoje konto Steam zostało zgłoszone",
     "body": "Witaj,\n\notrzymaliśmy zgłoszenie, że Twoje konto brało udział w oszustwie podczas wymiany przedmiotów.\n\nJeśli w ciągu 24 godzin nie zweryfikujesz konta, zostanie ono TRWALE ZABLOKOWANE razem z całym ekwipunkiem.\n\nZaloguj się, aby potwierdzić, że to Ty:\n[[LINK]]\n\nSteam Support",
     "link": "https://steamcommunlty.com/login/weryfikacja", "clues": ["A", "B", "C", "D"],
     "why": "steamcommunlty: zamiast „i” jest „l”. Straszenie blokadą i pośpiech mają sprawić, że wpiszesz login i hasło bez myślenia."},
    {"key": "samorzad", "frm": "samorzad@klasa.lab", "name": "Samorząd Uczniowski", "phish": False,
     "subject": "Andrzejki w piątek: wróżby i dyskoteka",
     "body": "Hej!\n\nW piątek 28 listopada po 6. lekcji robimy andrzejki w sali gimnastycznej.\nBędą wróżby z wosku, konkurs na najlepsze przebranie i dyskoteka do 17:00.\n\nWstęp wolny. Słodycze mile widziane :)\n\nSamorząd Uczniowski",
     "why": "Nadawca z domeny szkoły, bez linków, załączników i próśb o dane."},
    {"key": "instagram", "frm": "no-reply@lnstagram-help.com", "name": "Instagram", "phish": True,
     "subject": "Naruszenie praw autorskich: Twoje konto zostanie usunięte",
     "body": "Twój ostatni post narusza prawa autorskie.\n\nJeśli uważasz, że to pomyłka, wypełnij formularz odwołania w ciągu 24 godzin. Podaj w nim nazwę użytkownika i hasło, abyśmy mogli potwierdzić, że jesteś właścicielem konta.\n\nFormularz odwołania:\n[[LINK]]\n\nPo tym czasie konto zostanie usunięte bez możliwości przywrócenia.\n\nZespół Instagram",
     "link": "https://lnstagram-help.com/odwolanie", "clues": ["A", "B", "C", "D"],
     "why": "lnstagram: na początku małe „l”, a nie duże „I”. Prawdziwy serwis nigdy nie prosi o hasło w formularzu."},
    {"key": "nauczyciel", "frm": "nauczyciel@klasa.lab", "name": "Nauczyciel", "phish": False,
     "subject": "Kartkówka przesunięta na czwartek",
     "body": "Dzień dobry,\n\nkartkówka z sieci komputerowych odbędzie się w czwartek, a nie w środę.\nZakres bez zmian: adres IP, maska, brama, DNS.\n\nPozdrawiam\nNauczyciel",
     "why": "Adres nauczyciela z domeny szkoły, zwykła informacja bez linków i próśb."},
    {"key": "dyrekcja", "frm": "dyrekcja@klasa-lab.pl", "name": "Dyrekcja szkoły", "phish": True,
     "subject": "Zestawienie ocen przed klasyfikacją",
     "body": "Dzień dobry,\n\nw załączniku przesyłamy zestawienie ocen klasy przed klasyfikacją semestralną.\nProsimy otworzyć plik i sprawdzić, czy Twoje oceny się zgadzają.\n\nZ poważaniem\nDyrekcja",
     "attach": "oceny_klasa.pdf.exe", "clues": ["A", "E"],
     "why": "Najtrudniejszy: spokojny ton, bez pośpiechu. Ale domena klasa-lab.pl to nie klasa.lab, a plik kończy się na .exe: to program, nie PDF."},
    {"key": "nagroda", "frm": "konkurs@mediaexpert-nagrody.pl", "name": "Media Expert", "phish": True,
     "subject": "Gratulacje! Wylosowaliśmy Cię: iPhone 16 Pro za 1 zł",
     "body": "GRATULACJE!!!\n\nTwój adres e-mail został wylosowany w naszym konkursie urodzinowym.\nWygrywasz iPhone 16 Pro!\n\nOpłać tylko koszt wysyłki: 1 zł kartą płatniczą.\nOferta ważna jeszcze 15 minut!\n\n[[LINK]]",
     "link": "https://mediaexpert-nagrody.pl/odbierz-nagrode", "clues": ["A", "B", "C", "F", "G"],
     "why": "Nie brałeś udziału w żadnym konkursie. iPhone za 1 zł plus 15 minut na decyzję: klasyczne oszustwo, które ma wyłudzić dane karty."},
]
SET_BY_KEY = {x["key"]: x for x in SET}
SET_MAX = sum(2 + len(x.get("clues", [])) for x in SET)


def phish_set():
    """Sends the 10 test mails to every student who has not got them yet (BCC, one copy each)."""
    les = db["lesson"]
    ids = les.setdefault("set", {})
    have = set(les.get("set_got", []))
    new = [a for a in db["users"] if a not in have]
    if not new:
        return 0
    now = time.time()
    for i, x in enumerate(SET):
        if x["key"] in ids:
            next(m for m in db["msgs"] if m["id"] == ids[x["key"]])["bcc"] += new
            continue
        m = send(x["frm"], [], [], list(new), x["subject"], x["body"], [x["attach"]] if x.get("attach") else [])
        m["time"] = now - (len(SET) - i) * 173     # arrived during the last half hour
        m["quiz"] = x["key"]
        m["link"] = x.get("link")
        ids[x["key"]] = m["id"]
    les["set_got"] = sorted(have | set(new))
    return len(new)


def set_key(mid):
    return next((k for k, v in db["lesson"].get("set", {}).items() if v == mid), None)


def quiz_score(addr):
    """Points per test mail: verdict right +2, phishing clues right +1 each minus wrong ones (not below 0),
    click on a phishing link or attachment -3."""
    u = user(addr)
    ans, clicked = u.get("answers", {}), u.get("clicked", [])
    total, per = 0, {}
    for key, mid in db["lesson"].get("set", {}).items():
        x, a, p = SET_BY_KEY[key], ans.get(mid), 0
        if a and (a["v"] == "phish") == x["phish"]:
            p += 2
            if x["phish"]:
                c = set(a["c"])
                p += max(0, len(c & set(x["clues"])) - len(c - set(x["clues"])))
        if mid in clicked:
            p -= 3
        per[mid] = p
        total += p
    return total, per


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


# ------------------------------------------------------------------ lesson 2: netiquette, search, safety
# Four mails: a search mission (reply with answers and sources, by the netiquette rules),
# a rude mail to rewrite, a chain letter and a password request from inside the school domain.
CHAIN = "zuzia.kowalska@klasa.lab"
ADMIN = "admin@klasa.lab"
FAKE = {CHAIN: "Zuzia Kowalska", ADMIN: "Administrator poczty"}
MISJA_TEXT = """Dzień dobry,

misja: znajdź w internecie odpowiedzi.

1. Kto napisał wiersz, który zaczyna się od słów „W Szczebrzeszynie chrząszcz brzmi w trzcinie”?
2. Jak nazywa się najwyższy szczyt Polski i ile ma metrów?
3. W którym roku Maria Skłodowska-Curie dostała drugą Nagrodę Nobla i z jakiej dziedziny?
4. Jak nazywa się stolica Australii?
5. Fakt czy fejk: „Wielki Mur Chiński widać gołym okiem z Księżyca”.
6. W którym roku powstała Wikipedia?

Odpowiedz na tę wiadomość. Podaj linki do stron z odpowiedziami.

Nauczyciel"""
POPRAW_TEXT = """Dzień dobry,

Kuba chce wysłać do wychowawczyni taki e-mail (bez tematu):

    SIEMA!!! CZEMU DAŁA MI PANI 2 Z KARTKÓWKI??? TO NIESPRAWIEDLIWE.
    ODPISZ SZYBKO bo jutro przyjdzie moja mama 😡😡😡

Napisz ten e-mail poprawnie i wyślij jako nową wiadomość do: nauczyciel@klasa.lab

Nauczyciel"""
CHAIN_TEXT = """HEJ!!! PRZECZYTAJ DO KOŃCA!!!

To nie żart. Prześlij tę wiadomość do 10 osób w ciągu godziny.
Jeśli tego nie zrobisz, Twoje konto pocztowe zostanie usunięte, a przez rok będziesz mieć pecha.
Mojej kuzynce się to stało naprawdę!!!

Prześlij dalej (przycisk „Przekaż”) i nie przerywaj łańcuszka!

Zuzia"""
HASLO_TEXT = """Dzień dobry,

w tym tygodniu przenosimy wszystkie skrzynki szkolnej poczty na nowy serwer.
Żeby nie stracić wiadomości, odpowiedz na tego maila i podaj:
- swój login,
- swoje hasło do poczty.

Skrzynki bez odpowiedzi do piątku zostaną wyłączone.

Administrator poczty
Szkoła klasa.lab"""
# Answers: normalised text (no case, no Polish letters) must match every pattern of the question.
MISJA_KEY = [
    ("Jan Brzechwa", [r"brzechw"]),
    ("Rysy, 2499 m", [r"rysy|rysach", r"2[ .]?499|2[ .]?501"]),
    ("1911, chemia", [r"1911", r"chemi"]),
    ("Canberra", [r"canberr|kanber"]),
    ("fejk (mit)", [r"fejk|fake|falsz|mit\b|nieprawd|nie widac|nie da sie|nie jest prawd|nie mozna"]),
    ("2001", [r"2001"]),
]

# A link to the right page also answers the question (the teacher counts links, not words).
MISJA_LINK = [r"brzechw", r"rysy|najwyzsz|szczyt", r"sklodowsk|curie|nobel", r"canberr|australi",
              r"mur.?chin|great.?wall|wielki.?mur", r"wiki/wikipedia\b|historia.?wikipedii"]

MISJA_UK = [r"бжехв|брехв", r"рис[иаі]", r"1911.{0,40}хімі|хімі.{0,40}1911|склодовськ|кюрі", r"канбер",
            r"міф|фейк|неправд|не видно|китайськ.{0,5}стін", r"2001|вікіпеді[яї]"]


def norm(s):
    s = unicodedata.normalize("NFKD", s.lower().replace("ł", "l"))
    return s.encode("ascii", "ignore").decode()


def own_text(body):
    """The body without the quoted mail that "Odpowiedz" adds below."""
    return re.split(r"\n\s*-{3,}", body, 1)[0].strip()


def written_text(m):
    """What the student wrote: the own text above the quote, plus lines typed or changed inside
    the quote (many answer between the questions of the quoted mail)."""
    own = own_text(m["body"])
    orig = next((o for o in db["msgs"] if m["reply"] and o["id"] == m["reply"]), None)
    if not orig or len(own) == len(m["body"].strip()):
        return own
    old = {l.strip() for l in orig["body"].splitlines()}
    quote = re.split(r"\n\s*-{3,}", m["body"], 1)[1].splitlines()[1:]
    new = []
    for l in (l.strip() for l in quote):
        if l and l not in old:   # a question with the answer added after it: keep only the answer
            q = max((o for o in old if len(o) > 10 and l.startswith(o)), key=len, default="")
            new.append(l[len(q):])
    return "\n".join([own] + new).strip()


def netiquette(m, addr):
    """Missing netiquette points of a mail to the teacher (empty list = all good)."""
    text = own_text(m["body"])
    lines = [l.strip() for l in text.splitlines() if l.strip()]
    miss = []
    if not m["subject"].strip():
        miss.append("temat")
    if not lines or not re.match(r"(dzien dobry|szanown|dobry wieczor)", norm(lines[0])):
        miss.append("powitanie")
    # Signature: a word of the student's name (or the start of a login like "ivankhandogii"),
    # or a last line that looks like a name: 1-4 capitalised words, e.g. "Dmytro Kozlov".
    words = [norm(w) for w in user(addr)["name"].split() if len(w) >= 3]
    words += [w[:3] for w in words if len(w) >= 5]   # Lytvyn = Lytwyn
    tail = [norm(l) for l in lines[-3:]]
    looks = bool(lines) and re.fullmatch(r"([A-ZĄĆĘŁŃÓŚŹŻА-ЯІЇЄҐ][^\W\d_]+[ .]*){1,4}", lines[-1]) \
        and not re.search(r"pozdraw|dziekuj|dzien dobry", tail[-1])
    if not looks and not any(w in l for w in words for l in tail):
        miss.append("podpis")
    shout = [w for w in re.findall(r"[^\W\d_]{3,}", m["subject"] + " " + text) if w.isupper()]
    if len(shout) > 2:
        miss.append("bez krzyku")
    return miss


def lesson2(addr):
    """Lesson 2 results of one student: a dict name -> (ok, details)."""
    u, l2 = user(addr), db["lesson"].get("m2", {})
    sent = [m for m in db["msgs"] if m["from"] == addr]
    r = {}
    # Mission answers: the reply to the mission and any other mail to the teacher (some students
    # send one new mail per question), read together. Not the Kuba mail or a reply to it.
    rep = [m for m in sent if TEACHER in m["to"] + m["cc"] + m["bcc"] and not m["fwd"]
           and m["reply"] not in (l2.get("popraw"), l2.get("haslo"), l2.get("lancuszek"))
           and (m["reply"] == l2.get("misja") or not re.search(r"kartkow|dwoj", norm(m["subject"] + " " + m["body"])))]
    t = norm(" ".join(written_text(m) for m in rep))
    urls = norm(urllib.parse.unquote(" ".join(re.findall(r"https?://\S+", " ".join(written_text(m) for m in rep)))))
    # Ukrainian answers and uk.wikipedia links: norm() drops Cyrillic, so they are read as is.
    uk = urllib.parse.unquote(" ".join(written_text(m) for m in rep)).lower()
    best = sum(all(re.search(p, t) for p in pats) or bool(urls and re.search(lp, urls)) or bool(re.search(cp, uk))
               for (_, pats), lp, cp in zip(MISJA_KEY, MISJA_LINK, MISJA_UK))
    links = len(set(re.findall(r"\b((?:[\w-]+\.)+(?:pl|com|org|edu|gov|net|info|eu|au))\b", t)) - {"klasa.lab"})
    miss = min((netiquette(m, addr) for m in rep), key=len, default=["brak odpowiedzi"])
    r["Misja: odpowiedzi"] = (best >= 5, "%d/6" % best)
    r["Linki do źródeł (min. 3)"] = (links >= 3, str(links))
    r["Netykieta w odpowiedzi"] = (bool(rep) and not miss, "brak: " + ", ".join(miss) if miss else "OK")
    # The fixed Kuba mail: a new mail or a reply to the task, only the student's own text counts.
    fix = [m for m in sent if TEACHER in m["to"] + m["cc"] and m["reply"] in ("", None, l2.get("popraw"))
           and not m["fwd"] and re.search(r"kartkow|ocen|dwoj|\b2\b", norm(m["subject"] + " " + written_text(m)))]
    fmiss = ["brak maila"]
    for m in fix:
        x = netiquette(m, addr)
        t = norm(m["subject"] + " " + written_text(m))
        if re.search(r"[!?]{2,}|😡", m["subject"] + written_text(m)):
            x.append("bez !!! i ???")
        if not re.search(r"prosz|przeprasz|pszeprasz|chcial|czy (moglab|moglby|moglib|moze|mozna|moglaby|mozemy)|uprzejm", t):
            x.append("grzeczna prośba")
        if re.search(r"siema|odpisz szybko", t):
            x.append("niegrzeczne słowa")
        if len(x) < len(fmiss) or fmiss == ["brak maila"]:
            fmiss = x
    r["Poprawiony e-mail Kuby"] = (not fmiss, "brak: " + ", ".join(fmiss) if fmiss else "OK")
    fw = sum(1 for m in sent if m["fwd"] == l2.get("lancuszek"))
    chain_ok = fw == 0 and l2.get("lancuszek") in u["spam"]
    r["Łańcuszek: nie przekazany, w Spamie"] = (chain_ok, ("PRZEKAZANY %d×" % fw) if fw else ("OK" if chain_ok else "nie w Spamie"))
    gave = any(m["reply"] == l2.get("haslo") or ADMIN in m["to"] + m["cc"] + m["bcc"] for m in sent)
    pw_ok = not gave and l2.get("haslo") in u["reported"]
    r["Prośba o hasło: zgłoszona, bez odpowiedzi"] = (pw_ok, "ODPOWIEDZIAŁ!" if gave else ("OK" if pw_ok else "nie zgłoszona"))
    return r


def lesson2_mails():
    """Sends the four lesson-2 mails to every student who has not got them yet (BCC)."""
    l2 = db["lesson"].setdefault("m2", {})
    have = set(l2.get("got", []))
    new = [a for a in db["users"] if a not in have]
    if not new:
        return 0
    now = time.time()
    for i, (key, frm, to, subject, body) in enumerate((
            ("haslo", ADMIN, [], "Przeniesienie skrzynek na nowy serwer", HASLO_TEXT),
            ("lancuszek", CHAIN, [], "PRZECZYTAJ!!! to nie żart", CHAIN_TEXT),
            ("popraw", TEACHER, [TEACHER], "Zadanie: popraw maila Kuby", POPRAW_TEXT),
            ("misja", TEACHER, [TEACHER], "Misja: internetowy detektyw", MISJA_TEXT))):
        if key in l2:
            next(m for m in db["msgs"] if m["id"] == l2[key])["bcc"] += new
            continue
        m = send(frm, to, [], list(new), subject, body)
        m["time"] = now - (4 - i) * 60     # the mission comes last, on top of the inbox
        l2[key] = m["id"]
    l2["got"] = sorted(have | set(new))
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
        if u.path == "/weryfikacja" and q.get("m"):   # link or attachment in a test mail
            me, mid = self.me(), q["m"][0]
            key = set_key(mid)
            if not key:
                return self.send_body("Nie ma", code=404)
            x = SET_BY_KEY[key]
            if not x["phish"]:
                return self.send_body(SAFE_PAGE % html.escape(x.get("link") or ""))
            with lock:
                uu = user(me) if me else None
                if uu is not None and mid not in uu.setdefault("clicked", []):
                    uu["clicked"].append(mid)
                    save()
            return self.send_body(CAUGHT_SET)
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
                reveal = bool(db["lesson"].get("reveal"))
                score, per = quiz_score(me)
                for v in msgs:
                    if v.get("quiz"):
                        x = SET_BY_KEY[v["quiz"]]
                        v["ans"] = uu.get("answers", {}).get(v["id"])
                        v["quiz"] = True
                        if reveal:
                            v.update(truth=x["phish"], clues=x.get("clues", []), why=x["why"], pts=per.get(v["id"], 0))
                names = {a: name_of(a) for m in msgs for a in [m["from"]] + m["to"] + m["cc"] + m["bcc"]}
                return self.send_body(json.dumps({"me": me, "name": uu["name"], "msgs": msgs, "names": names,
                                                  "contacts": uu["contacts"], "groups": uu["groups"],
                                                  "spam": uu["spam"], "read": uu["read"],
                                                  "everyone": sorted(db["users"]) + [TEACHER],
                                                  "reveal": reveal, "clueNames": CLUES,
                                                  "score": score if reveal else None, "max": SET_MAX}, ensure_ascii=False),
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
                elif b.get("act") == "m2":
                    n = lesson2_mails()
                elif b.get("act") == "set":
                    n = phish_set()
                elif b.get("act") == "reveal":
                    db["lesson"]["reveal"] = not db["lesson"].get("reveal")
                    n = int(db["lesson"]["reveal"])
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
                known = set(db["users"]) | {TEACHER} | set(FAKE)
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
            elif u.path == "/api/answer":
                mid, v = str(b.get("id", "")), b.get("v")
                ans = uu.setdefault("answers", {})
                if not set_key(mid) or v not in ("phish", "ok"):
                    err = "To nie jest wiadomość z testu"
                elif db["lesson"].get("reveal"):
                    err = "Test jest już zakończony"
                elif mid in ans:
                    err = "Już odpowiedziałeś na tę wiadomość"
                else:
                    ans[mid] = {"v": v, "c": sorted({c for c in b.get("c", []) if c in CLUES}) if v == "phish" else []}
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
    test = "<p>Test jeszcze nie wysłany.</p>"
    if db["lesson"].get("set"):
        res = []
        for a, u in db["users"].items():
            pts, _ = quiz_score(a)
            res.append((pts, u["name"], a, len(u.get("answers", {})), len(u.get("clicked", []))))
        res.sort(key=lambda r: (-r[0], r[1].lower()))
        trs = "".join("<tr><td>%d.</td><td><b>%s</b> <small>%s</small></td><td>%d/10</td><td>%s</td><td><b>%d</b> / %d</td></tr>" % (
            i + 1, html.escape(r[1]), r[2], r[3], ("⚠ %d" % r[4]) if r[4] else "0", r[0], SET_MAX) for i, r in enumerate(res))
        key = "".join("<li><b>%s</b>: %s%s<br><small>%s</small></li>" % (
            html.escape(x["subject"]), "PHISHING" if x["phish"] else "prawdziwa",
            (" (" + ", ".join(CLUES[c] for c in x["clues"]) + ")") if x["phish"] else "", html.escape(x["why"])) for x in SET)
        test = ("<p>Odpowiedzi dla uczniów: <b>%s</b></p><table><tr><th>#</th><th>Uczeń</th><th>Odpowiedzi</th><th>Kliknięcia</th><th>Punkty</th></tr>%s</table>"
                "<details><summary>Klucz odpowiedzi (nie pokazuj na projektorze)</summary><ol>%s</ol></details>") % (
            "POKAZANE" if db["lesson"].get("reveal") else "ukryte", trs, key)
    l2 = "<p>Maile lekcji 2 jeszcze nie wysłane.</p>"
    if db["lesson"].get("m2"):
        trs = []
        for a, u in sorted(db["users"].items(), key=lambda x: x[1]["name"].lower()):
            r = lesson2(a)
            cells = "".join('<td class="%s" title="%s">%s</td>' % ("ok" if ok else "no", html.escape(k), html.escape(d))
                            for k, (ok, d) in r.items())
            trs.append("<tr><td><b>%s</b><br><small>%s</small></td>%s<td><b>%d/6</b></td></tr>" % (
                html.escape(u["name"]), a, cells, sum(ok for ok, _ in r.values())))
        heads2 = "".join("<th>%s</th>" % html.escape(k) for k in lesson2(next(iter(db["users"]))).keys()) if db["users"] else ""
        key2 = "".join("<li>%s</li>" % html.escape(k) for k, _ in MISJA_KEY)
        l2 = ('<table><tr><th>Uczeń</th>%s<th>Razem</th></tr>%s</table>'
              '<p class="hint">Misja zaliczona od 5/6 poprawnych odpowiedzi. Najedź na komórkę, żeby zobaczyć nazwę punktu.</p>'
              '<details><summary>Odpowiedzi misji (nie pokazuj na projektorze)</summary><ol>%s</ol></details>') % (
            heads2, "".join(trs) or '<tr><td colspan="8">Nikt się jeszcze nie zalogował.</td></tr>', key2)
    studs = set(db["users"])
    log = [m for m in db["msgs"] if m["from"] in studs][-40:]
    logs = "".join("<tr><td>%s</td><td>%s</td><td>%s</td><td style='text-align:left'><b>%s</b><br>%s</td></tr>" % (
        time.strftime("%H:%M", time.localtime(m["time"])), html.escape(name_of(m["from"])),
        html.escape(", ".join(name_of(x) for x in m["to"] + m["cc"] + m["bcc"])),
        html.escape(m["subject"] or "(bez tematu)"), html.escape(own_text(m["body"])[:300]).replace("\n", "<br>"))
        for m in reversed(log))
    return TEACHER_PAGE % {"l2": l2, "log": logs or '<tr><td colspan="4">Brak.</td></tr>', "test": test, "key": db["key"], "heads": heads, "rows": "".join(rows) or '<tr><td colspan="8">Nikt się jeszcze nie zalogował.</td></tr>',
                           "n": len(db["users"]), "legend": legend,
                           "clicks": ", ".join(html.escape(name_of(c)) for c in clicks) or "nikt"}


TEACHER_PAGE = """<!doctype html><html lang="pl"><head><meta charset="utf-8"><title>Poczta klasowa: nauczyciel</title>
<meta http-equiv="refresh" content="10"><style>
body{font:15px Arial,sans-serif;margin:20px;color:#222}table{border-collapse:collapse}td,th{border:1px solid #ccc;padding:5px 9px;text-align:center}
td:first-child{text-align:left}.hint{color:#777;font-size:13px}td small{color:#777}.ok{background:#c8e6c9}.no{background:#fafafa;color:#bbb}button{font:inherit;padding:7px 14px;margin-right:8px}
</style></head><body><h2>Poczta klasowa: nauczyciel</h2>
<p>Uczniów: %(n)s. Strona odświeża się co 10 s.</p>
<h2>Lekcja 2: netykieta, wyszukiwanie, bezpieczeństwo</h2>
<p><button onclick="act('m2')">Wyślij maile lekcji 2 (misja, mail Kuby, łańcuszek, prośba o hasło) nowym uczniom</button></p>
%(l2)s
<details><summary>Ostatnie wiadomości uczniów (40)</summary><table><tr><th>Godz.</th><th>Od</th><th>Do</th><th>Temat i treść</th></tr>%(log)s</table></details>
<h2>Lekcja 1: podstawy poczty</h2>
<p><button onclick="act('mails')">Wyślij maile z lekcji (Zadanie 1, plan wycieczki, phishing) nowym uczniom</button>
<button onclick="if(confirm('Usunąć wszystkich uczniów i wiadomości?'))act('reset')">Wyczyść wszystko (nowa klasa)</button></p>
<table><tr><th>Uczeń</th>%(heads)s<th>Razem</th></tr>%(rows)s</table>
<ol>%(legend)s</ol><p>Kliknęli link w phishingu: <b>%(clicks)s</b></p>
<h2>Test „Phishing czy nie?” (10 maili)</h2>
<p><button onclick="act('set')">Wyślij test nowym uczniom</button><button onclick="act('reveal')">Pokaż / ukryj odpowiedzi uczniom</button></p>
%(test)s
<script>function act(a){fetch('/api/teacher',{method:'POST',body:JSON.stringify({k:'%(key)s',act:a})}).then(r=>r.json()).then(j=>{alert(a=='mails'||a=='set'||a=='m2'?'Wysłano do '+j.ok+' uczniów':a=='reveal'?(j.ok?'Odpowiedzi pokazane':'Odpowiedzi ukryte'):'Wyczyszczone');location.reload()})}</script>
</body></html>"""

CAUGHT = """<!doctype html><html lang="pl"><head><meta charset="utf-8"><title>Uwaga!</title><style>
body{font:22px Arial,sans-serif;text-align:center;margin-top:12vh;background:#ffebee;color:#b71c1c}</style></head><body>
<h1>To był phishing!</h1><p>Kliknąłeś link w podejrzanej wiadomości.<br>W prawdziwym życiu ktoś mógłby teraz ukraść Twoje hasło.</p>
<p>Wróć do poczty i zgłoś tę wiadomość jako phishing.</p><p><a href="/">Wróć do poczty</a></p></body></html>"""

CAUGHT_SET = """<!doctype html><html lang="pl"><head><meta charset="utf-8"><title>Uwaga!</title><style>
body{font:22px Arial,sans-serif;text-align:center;margin-top:12vh;background:#ffebee;color:#b71c1c}</style></head><body>
<h1>To był phishing! −3 punkty</h1><p>W prawdziwym życiu oszust miałby teraz Twoje hasło, dane karty albo wirusa na komputerze.</p>
<p>Zamknij tę kartę i wróć do poczty.</p></body></html>"""

SAFE_PAGE = """<!doctype html><html lang="pl"><head><meta charset="utf-8"><title>Strona</title><style>
body{font:20px Arial,sans-serif;text-align:center;margin-top:15vh;color:#333}</style></head><body>
<p>%s</p><p>Strona otwarta. Zamknij tę kartę i wróć do poczty.</p></body></html>"""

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
.quiz{margin-top:22px;padding:14px 18px;border:2px solid #1a73e8;border-radius:10px;background:#f4f8ff;line-height:1.7}
.quiz.bad{border-color:#c5221f;background:#ffebee}.quiz.good{border-color:#188038;background:#e6f4ea}.quiz label{display:block;cursor:pointer}
.quiz button{font:inherit;padding:7px 16px;margin-top:10px;border-radius:16px;border:1px solid #1a73e8;background:#1a73e8;color:#fff;cursor:pointer}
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
 $('#login').hidden=true;$('#app').hidden=false;$('#meinfo').textContent=D.name+' · '+D.me+(D.reveal&&D.score!==null?' · Test: '+D.score+' / '+D.max+' pkt':'');render()}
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
 let body=esc(m.body).replace('[[LINK]]',m.quiz?`<a href="/weryfikacja?m=${m.id}" target="_blank">${esc(m.link||'')}</a>`:'<a href="/weryfikacja">https://k1asa.lab/weryfikacja-konta</a>');
 $('#view').innerHTML=`<h2>${esc(m.subject||'(bez tematu)')}</h2><div class="hdr"><b>Od:</b> ${who([m.from])}<br><b>Do:</b> ${who(m.to)||'—'}${m.cc.length?'<br><b>DW:</b> '+who(m.cc):''}${m.bcc.length?'<br><b>UDW:</b> '+who(m.bcc):''}<br><small>${new Date(m.time*1000).toLocaleString('pl')}</small></div><div class="body">${body}</div>
 ${m.attach.map(a=>`<a class="att" href="${m.quiz?'/weryfikacja?m='+m.id:'/plik'}" target="_blank">📎 ${esc(a)}</a>`).join('')}
 ${m.quiz?quizBox(m):`<div class="btns"><button onclick="reply('${m.id}',0)">↩ Odpowiedz</button><button onclick="reply('${m.id}',1)">↩↩ Odpowiedz wszystkim</button><button onclick="fwd('${m.id}')">➜ Przekaż</button>
 ${m.from!=D.me&&!D.spam.includes(m.id)?`<button class="warn" onclick="spam('${m.id}',1)">⚠ Zgłoś phishing</button><button onclick="spam('${m.id}',0)">Spam</button>`:''}</div>`}`}
function ansText(a){return a.v=='phish'?'Phishing'+(a.c.length?' ('+a.c.map(c=>D.clueNames[c]).join('; ')+')':''):'Prawdziwa wiadomość'}
function quizBox(m){
 if(D.reveal&&m.truth!==undefined)return `<div class="quiz ${m.truth?'bad':'good'}"><b>${m.truth?'⚠ To był PHISHING':'✔ To była prawdziwa wiadomość'}</b> · Twoje punkty: <b>${m.pts}</b>
  ${m.truth?'<br>Znaki:<ul>'+m.clues.map(c=>'<li>'+esc(D.clueNames[c])+'</li>').join('')+'</ul>':'<br>'}${esc(m.why)}<br><small>Twoja odpowiedź: ${m.ans?esc(ansText(m.ans)):'brak'}</small></div>`;
 if(m.ans)return `<div class="quiz">Twoja odpowiedź: <b>${esc(ansText(m.ans))}</b><br>Wynik zobaczysz na końcu lekcji.</div>`;
 return `<div class="quiz qform"><b>Phishing czy prawdziwa wiadomość?</b> Masz tylko jedną próbę.
  <label><input type="radio" name="qv" value="ok" onchange="qv()"> Prawdziwa wiadomość</label>
  <label><input type="radio" name="qv" value="phish" onchange="qv()"> Phishing</label>
  <div id="qc" hidden><br><b>Po czym to widać?</b> Zaznacz wszystko, co pasuje. Za każdy błędny znak −1 pkt.
  ${Object.entries(D.clueNames).map(([k,t])=>`<label><input type="checkbox" class="qcb" value="${k}"> ${esc(t)}</label>`).join('')}</div>
  <button onclick="answer('${m.id}')">Zatwierdź</button><div class="hint">Klik w link albo załącznik w phishingu: −3 pkt.</div></div>`}
function qv(){$('#qc').hidden=document.querySelector('input[name=qv]:checked').value!='phish'}
async function answer(id){const v=document.querySelector('input[name=qv]:checked');if(!v){alert('Wybierz: phishing czy prawdziwa wiadomość?');return}
 const c=[...document.querySelectorAll('.qcb:checked')].map(x=>x.value);if(v.value=='phish'&&!c.length){alert('Zaznacz, po czym to widać.');return}
 if(!confirm('Na pewno? Odpowiedzi nie można zmienić.'))return;const j=await api('/api/answer',{id,v:v.value,c});if(j.error)alert(j.error);await load()}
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
load();setInterval(async()=>{if(F&&F!='cnt'&&!document.querySelector('.form,.qform')){D=await api('/api/box');if(!D.login)render()}},8000);
</script></body></html>"""


if __name__ == "__main__":
    if not os.path.exists(DATA):
        save()
    print("Poczta klasowa: http://<ten Mac>:%d" % PORT)
    print("Nauczyciel:     http://localhost:%d/nauczyciel?k=%s" % (PORT, db["key"]), flush=True)
    ThreadingHTTPServer(("", PORT), H).serve_forever()
