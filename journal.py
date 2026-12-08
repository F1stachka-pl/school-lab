"""Class journal: who is at which computer, attendance and grades.

The teacher starts a lesson for a class in the Journal view. Every signed-in PC then shows a
full-screen sign-in window (agent extra.ps1 "signin"): the student types their first and last
name, two students at one PC type both names separated by a comma. The names are matched
against the class list in data/klasy.json, written in Cyrillic or in Latin letters.

Present = signed in. Absent = on the class list, not signed in.
Grade = the last "Check" of the lesson on that PC: the panel reads "wynik: X/Y" (and
"quiz: X/Y") from the output and turns the percentage into a Polish 1-6 and a Ukrainian 1-12
grade with the thresholds of the class's profile in data/oceny.json.

Honesty marks: late sign-in, a pair at one PC, the same work ("odcisk: <hash>") on two PCs,
a jump of many points in a few minutes, a name that tried to sign in on a second PC.
"""
import csv
import io
import json
import math
import os
import re
import secrets
import threading
import time
import unicodedata

DEFAULT_CONFIG = {
    "profiles": {
        "simple": {
            "label": "Simple",
            # [minimum %, Polish grade], highest first; below the last one: 1
            "pl": [[95, 6], [75, 5], [55, 4], [35, 3], [15, 2]],
            "ua": "round",          # 12-point grade: round to the nearest point
            "auto_check": 0,        # minutes between automatic checks, 0 = only by hand and at the end
            "late": 10,             # minutes after the start that count as late
        },
        "strict": {
            "label": "Strict",
            "pl": [[98, 6], [85, 5], [70, 4], [55, 3], [40, 2]],
            "ua": "floor",          # 12-point grade: never rounded up
            "auto_check": 5,
            "late": 5,
        },
    },
    # class number (the part before the dot: "5.1" -> 5) -> profile
    "grades": {"5": "simple", "6": "simple", "7": "simple", "8": "simple",
               "9": "strict", "10": "strict", "11": "strict"},
}

# Student-facing text (Polish), shown by the sign-in window on the PCs.
TEXT = {
    "title": "Zaloguj się na lekcję",
    "label": "Imię i nazwisko",
    "hint": "Dwie osoby przy komputerze: wpisz oba nazwiska po przecinku.",
    "button": "Zaloguj",
}

CYR = {"а": "a", "б": "b", "в": "v", "г": "h", "ґ": "g", "д": "d", "е": "e", "є": "ie", "ж": "zh",
       "з": "z", "и": "y", "і": "i", "ї": "i", "й": "i", "к": "k", "л": "l", "м": "m", "н": "n",
       "о": "o", "п": "p", "р": "r", "с": "s", "т": "t", "у": "u", "ф": "f", "х": "kh", "ц": "ts",
       "ч": "ch", "ш": "sh", "щ": "shch", "ь": "", "ю": "iu", "я": "ia", "ё": "io", "ы": "y",
       "э": "e", "ъ": ""}
# Spellings that differ between Ukrainian, Polish and English transliteration end up the same.
LOOSE = [("shch", "s"), ("szcz", "s"), ("sch", "s"), ("sh", "s"), ("sz", "s"), ("zh", "z"),
         ("rz", "z"), ("kh", "h"), ("ch", "c"), ("cz", "c"), ("ts", "c"), ("tz", "c"), ("g", "h"),
         ("ck", "k"), ("q", "k"), ("w", "v"), ("x", "ks"), ("y", "i"), ("j", "i"),
         ("ie", "e"), ("ia", "a"), ("iu", "u"), ("io", "o"), ("ii", "i")]


def translit(s):
    s = s.lower().replace("ł", "l")
    s = "".join(CYR.get(ch, ch) for ch in s)
    s = unicodedata.normalize("NFKD", s)
    return "".join(ch for ch in s if not unicodedata.combining(ch))


def loose(word):
    w = re.sub(r"[^a-z]", "", translit(word))
    for a, b in LOOSE:
        w = w.replace(a, b)
    return re.sub(r"(.)\1+", r"\1", w)


def latin(name):
    """Name in Latin letters for the sign-in suggestions: "Коваленко Олена" -> "Kovalenko Olena"."""
    return " ".join(w[:1].upper() + w[1:] for w in re.sub(r"[^a-z\- ]", "", translit(name)).split())


def lev(a, b):
    prev = list(range(len(b) + 1))
    for i, ca in enumerate(a, 1):
        cur = [i]
        for j, cb in enumerate(b, 1):
            cur.append(min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (ca != cb)))
        prev = cur
    return prev[-1]


def words(text):
    return [w for w in re.split(r"[\s\-]+", text.strip()) if w]


def name_distance(typed, name):
    """Distance between what was typed and a list name, in either word order."""
    t = [loose(w) for w in words(typed)]
    if len(t) < 2:
        return 99
    # "Шевчук Андрій-Петро" also matches "Shevchuk Andrii".
    full = name.split()
    variants = {name, " ".join(w.split("-")[0] for w in full)}
    best = 99
    for v in variants:
        n = [loose(w) for w in words(v)]
        best = min(best, lev("".join(t), "".join(n)), lev("".join(t[::-1]), "".join(n)),
                   lev("".join(sorted(t)), "".join(sorted(n))))
    return best


def match_name(typed, roster):
    """Best list name for typed text, or None. Small typos and other alphabets are allowed."""
    if not roster:
        return None
    scored = sorted((name_distance(typed, n), n) for n in roster)
    best, name = scored[0]
    allowed = max(1, len(loose(name)) // 5)
    if best > allowed:
        return None
    if len(scored) > 1 and scored[1][0] == best and scored[1][1] != name:
        return None   # two names equally close: ask to type it better
    return name


def split_names(text):
    parts = re.split(r"[,;+&/]|\s+(?:i|oraz|та|і|и|and)\s+", text)
    return [re.sub(r"\s+", " ", p).strip(" .") for p in parts if p.strip(" .")]


POINTS_RE = re.compile(r"\b(wynik|quiz|bonus)\s*:\s*(\d+)\s*/\s*(\d+)", re.I)
HASH_RE = re.compile(r"\bodcisk\s*:\s*([0-9a-fA-F]{6,64})")


def parse_check(lines):
    """Points from a Check output. bonus adds points without adding to the maximum."""
    for line in reversed(lines):
        found = POINTS_RE.findall(line)
        if not found:
            continue
        pts = mx = 0
        for label, a, b in found:
            pts += int(a)
            if label.lower() != "bonus":
                mx += int(b)
        h = HASH_RE.search(line)
        return {"pts": pts, "max": mx, "text": line[:400], "hash": h.group(1).lower() if h else ""}
    return None


class Journal:
    def __init__(self, data_dir, hooks):
        """hooks: lessons() -> list of lessons, host_info(name) -> {online, user},
        run_check(names, lesson, step, session_id) -> starts the Check step on these PCs."""
        self.lock = threading.RLock()
        self.hooks = hooks
        self.f_classes = os.path.join(data_dir, "klasy.json")
        self.f_config = os.path.join(data_dir, "oceny.json")
        self.f_book = os.path.join(data_dir, "dziennik.json")
        self.classes = self._load(self.f_classes, {})
        cfg = self._load(self.f_config, {})
        self.config = json.loads(json.dumps(DEFAULT_CONFIG))
        self.config["profiles"].update(cfg.get("profiles", {}))
        self.config["grades"].update(cfg.get("grades", {}))
        self.book = self._load(self.f_book, {"active": None, "sessions": []})
        self.pushed = {}   # pc -> last time the panel asked it to show the sign-in window
        self.last_auto = 0.0

    # ------------------------------------------------------------------ storage

    @staticmethod
    def _load(path, default):
        try:
            with open(path, encoding="utf-8") as f:
                return json.load(f)
        except (OSError, ValueError):
            return default

    @staticmethod
    def _save(path, obj):
        tmp = path + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(obj, f, ensure_ascii=False, indent=1)
        os.replace(tmp, path)

    def save(self):
        self._save(self.f_book, self.book)

    # ------------------------------------------------------------------ lookups

    def session(self, sid=None):
        sid = sid or self.book.get("active")
        return next((s for s in self.book["sessions"] if s["id"] == sid), None) if sid else None

    def active(self):
        return self.session()

    def lesson(self, lid):
        return next((l for l in self.hooks["lessons"]() if l["id"] == lid), None)

    @staticmethod
    def check_step(lesson):
        """Index of the step that checks the work: "grade": true, or a script named *sprawdz*."""
        steps = (lesson or {}).get("steps", [])
        for i, st in enumerate(steps):
            if st.get("grade"):
                return i
        for i, st in enumerate(steps):
            if "sprawdz" in str(st.get("script", "")):
                return i
        return None

    def profile_of(self, klasa):
        num = re.match(r"\d+", klasa or "")
        pid = self.config["grades"].get(num.group(0) if num else "", "simple")
        return pid if pid in self.config["profiles"] else "simple"

    def grade(self, pct, pid):
        p = self.config["profiles"][pid]
        pl = 1
        for thr, g in sorted(p["pl"], key=lambda x: -x[0]):
            if pct >= thr:
                pl = g
                break
        raw = pct * 12 / 100
        ua = math.floor(raw + 1e-9) if p.get("ua") == "floor" else int(raw + 0.5)
        return pl, max(1, min(12, ua))

    # ------------------------------------------------------------------ teacher actions

    def set_class(self, klasa, text):
        klasa = re.sub(r"\s+", "", str(klasa))[:12]
        if not klasa:
            raise ValueError("Enter a class name, for example 5.1")
        names = []
        for line in str(text).splitlines():
            line = re.sub(r"^\s*\d+[.)]?\s*", "", line).strip()
            line = re.sub(r"\s+", " ", line.replace("’", "'").replace("ʼ", "'"))
            if line and line not in names:
                names.append(line)
        with self.lock:
            if names:
                self.classes[klasa] = names
            else:
                self.classes.pop(klasa, None)
            self._save(self.f_classes, self.classes)

    def set_config(self, cfg):
        with self.lock:
            for pid, p in (cfg.get("profiles") or {}).items():
                if pid not in self.config["profiles"]:
                    continue
                cur = self.config["profiles"][pid]
                if "pl" in p:
                    pl = sorted(([max(0, min(100, float(t))), int(g)] for t, g in p["pl"] if 2 <= int(g) <= 6),
                                key=lambda x: -x[0])
                    cur["pl"] = pl
                for k in ("auto_check", "late"):
                    if k in p:
                        cur[k] = max(0, min(45, int(p[k])))
                if p.get("ua") in ("round", "floor"):
                    cur["ua"] = p["ua"]
            for g, pid in (cfg.get("grades") or {}).items():
                if pid in self.config["profiles"]:
                    self.config["grades"][str(g)] = pid
            self._save(self.f_config, self.config)

    def start(self, klasa, lid):
        lesson = self.lesson(lid) if lid else None
        if lid and not lesson:
            raise ValueError("No such lesson")
        with self.lock:
            if self.active():
                raise ValueError("A lesson is already running. End it first.")
            s = {"id": secrets.token_hex(4), "klasa": klasa, "lesson": lid or "",
                 "lesson_title": (lesson or {}).get("title", ""), "profile": self.profile_of(klasa),
                 "start": time.time(), "end": None, "pcs": {}, "checks": {}, "override": {}, "events": []}
            self.book["sessions"].append(s)
            self.book["active"] = s["id"]
            self.pushed.clear()
            self.last_auto = time.time()
            self.save()
            return s

    def end(self):
        """Ends the lesson. With a Check step, checks every signed-in PC one last time:
        the results still count for this lesson when they come back."""
        with self.lock:
            s = self.active()
            if not s:
                raise ValueError("No lesson is running")
            s["end"] = time.time()
            self.book["active"] = None
            self.save()
            names = [pc for pc in s["pcs"] if (self.hooks["host_info"](pc) or {}).get("online")]
        lesson = self.lesson(s["lesson"]) if s["lesson"] else None
        step = self.check_step(lesson)
        if names and step is not None:
            self.hooks["run_check"](names, lesson, step, s["id"])
        return s

    def run_check_now(self):
        with self.lock:
            s = self.active()
            if not s:
                raise ValueError("No lesson is running")
            names = [pc for pc in s["pcs"] if (self.hooks["host_info"](pc) or {}).get("online")]
        lesson = self.lesson(s["lesson"]) if s["lesson"] else None
        step = self.check_step(lesson)
        if step is None:
            raise ValueError("This lesson has no Check step")
        if not names:
            raise ValueError("Nobody has signed in yet")
        self.hooks["run_check"](names, lesson, step, s["id"])
        return len(names)

    def override(self, sid, name, pl, ua, note):
        with self.lock:
            s = self.session(sid)
            if not s:
                raise ValueError("No such lesson")
            o = {}
            if pl not in (None, ""):
                if not 1 <= int(pl) <= 6:
                    raise ValueError("Polish grade: 1 to 6")
                o["pl"] = int(pl)
            if ua not in (None, ""):
                if not 1 <= int(ua) <= 12:
                    raise ValueError("Ukrainian grade: 1 to 12")
                o["ua"] = int(ua)
            if note:
                o["note"] = str(note)[:200]
            if o:
                s["override"][name] = o
            else:
                s["override"].pop(name, None)
            self.save()

    def assign(self, sid, name, pc):
        """Teacher marks a student as present (at a PC, or with pc "" without one) or removes
        a PC's sign-in (name ""), so the window asks again."""
        with self.lock:
            s = self.session(sid)
            if not s:
                raise ValueError("No such lesson")
            if not name:
                s["pcs"].pop(pc, None)
                self.pushed.pop(pc, None)
            else:
                for other in list(s["pcs"]):
                    s["pcs"][other]["names"] = [n for n in s["pcs"][other]["names"] if n != name]
                    if not s["pcs"][other]["names"]:
                        del s["pcs"][other]
                key = pc or "-"
                e = s["pcs"].setdefault(key, {"names": [], "at": time.time(), "by": "teacher"})
                if name not in e["names"]:
                    e["names"].append(name)
            self.save()

    def delete(self, sid):
        with self.lock:
            if self.book.get("active") == sid:
                raise ValueError("End the lesson first")
            self.book["sessions"] = [s for s in self.book["sessions"] if s["id"] != sid]
            self.save()

    # ------------------------------------------------------------------ student PCs

    def signin_state(self, pc):
        with self.lock:
            s = self.active()
            if not s:
                return {"need": False}
            roster = self.classes.get(s["klasa"], [])
            return dict(TEXT, need=pc not in s["pcs"], klasa="Klasa " + s["klasa"],
                        lesson=s.get("lesson_title", ""), names=roster + [latin(n) for n in roster])

    def signin(self, pc, text):
        text = re.sub(r"\s+", " ", str(text or "")).strip()[:120]
        with self.lock:
            s = self.active()
            if not s:
                return {"ok": True, "names": []}
            roster = self.classes.get(s["klasa"], [])
            parts = split_names(text)
            if not parts:
                return {"error": "Wpisz imię i nazwisko."}
            if len(parts) > 3:
                return {"error": "Najwyżej trzy osoby przy jednym komputerze."}
            found = []
            for p in parts:
                if len(words(p)) < 2:
                    return {"error": "Wpisz imię i nazwisko: %s" % p}
                n = match_name(p, roster) if roster else " ".join(w[:1].upper() + w[1:] for w in p.split())
                if not n:
                    return {"error": "Nie ma na liście klasy %s: %s. Sprawdź pisownię." % (s["klasa"], p)}
                if n in found:
                    return {"error": "Ta sama osoba dwa razy: %s" % n}
                found.append(n)
            for n in found:
                for other, e in s["pcs"].items():
                    if other == pc or n not in e["names"]:
                        continue
                    info = self.hooks["host_info"](other) or {}
                    if info.get("online") and info.get("user"):
                        s["events"].append({"t": time.time(), "pc": pc, "kind": "second_pc", "name": n, "other": other})
                        self.save()
                        return {"error": "%s jest już zalogowany(-a) na komputerze %s." % (n, num(other))}
            moved = []
            for n in found:
                for other in list(s["pcs"]):
                    if other != pc and n in s["pcs"][other]["names"]:
                        s["pcs"][other]["names"].remove(n)
                        moved.append(other)
                        if not s["pcs"][other]["names"]:
                            del s["pcs"][other]
            s["pcs"][pc] = {"names": found, "at": time.time(), "typed": text}
            if moved:
                s["events"].append({"t": time.time(), "pc": pc, "kind": "moved", "names": found, "from": moved})
            self.save()
            return {"ok": True, "names": found, "msg": "Witaj, " + ", ".join(found) + "!"}

    def wants_signin(self, pc, user):
        """Heartbeat: should this PC show the sign-in window now? At most every 45 s."""
        if not user:
            return False
        with self.lock:
            s = self.active()
            if not s or pc in s["pcs"]:
                return False
            now = time.time()
            if now - self.pushed.get(pc, 0) < 45:
                return False
            self.pushed[pc] = now
            return True

    # ------------------------------------------------------------------ results

    def on_check(self, job, pc, lines):
        """A lesson step finished on a PC: keep the points if it was this lesson's Check."""
        args = job.get("args") or {}
        lid = str(args.get("lesson", ""))
        r = parse_check(lines)
        if not r:
            return
        with self.lock:
            s = self.session(args.get("session")) if args.get("session") else self.active()
            if not s or s["lesson"] != lid:
                return
            lesson = self.lesson(lid)
            if args.get("step") != self.check_step(lesson):
                return
            r["t"] = time.time()
            s["checks"].setdefault(pc, []).append(r)
            del s["checks"][pc][:-60]
            self.save()

    def tick(self):
        """Every few seconds: automatic checks of the strict profile."""
        with self.lock:
            s = self.active()
            if not s or not s["lesson"]:
                return
            every = self.config["profiles"][s["profile"]].get("auto_check", 0)
            if not every or time.time() - self.last_auto < every * 60:
                return
            self.last_auto = time.time()
            names = [pc for pc in s["pcs"] if (self.hooks["host_info"](pc) or {}).get("online")]
            sid = s["id"]
        lesson = self.lesson(s["lesson"])
        step = self.check_step(lesson)
        if names and step is not None:
            self.hooks["run_check"](names, lesson, step, sid)

    def rows(self, s):
        """One row per student: on the list or signed in, with attendance, points and grades."""
        prof = self.config["profiles"].get(s["profile"], self.config["profiles"]["simple"])
        roster = self.classes.get(s["klasa"], [])
        where = {}
        for pc, e in s["pcs"].items():
            for n in e["names"]:
                where[n] = (pc, e)
        names = list(roster) + [n for n in where if n not in roster]
        last = {pc: c[-1] for pc, c in s["checks"].items() if c}
        by_hash = {}
        for pc, c in last.items():
            if c.get("hash") and c["pts"] > 0:
                by_hash.setdefault(c["hash"], []).append(pc)
        out = []
        for i, n in enumerate(names, 1):
            row = {"nr": i, "name": n, "in_list": n in roster, "present": n in where, "flags": []}
            o = s["override"].get(n, {})
            if n in where:
                pc, e = where[n]
                row.update(pc=pc if pc != "-" else "", at=e["at"])
                if e.get("by") == "teacher":
                    row["flags"].append("marked by teacher")
                if e["at"] - s["start"] > prof.get("late", 10) * 60:
                    row["flags"].append("late %d min" % ((e["at"] - s["start"]) // 60))
                partners = [m for m in e["names"] if m != n]
                if partners:
                    row["flags"].append("pair with " + ", ".join(partners))
                c = last.get(pc)
                if c:
                    pct = 100.0 * c["pts"] / c["max"] if c["max"] else 0.0
                    pl, ua = self.grade(min(pct, 100.0), s["profile"])
                    row.update(pts=c["pts"], max=c["max"], pct=round(pct), pl=pl, ua=ua, result=c["text"])
                    same = [x for x in by_hash.get(c.get("hash"), []) if x != pc]
                    if same:
                        row["flags"].append("same work as PC " + ", ".join(num(x) for x in same))
                    hist = s["checks"].get(pc, [])
                    for a, b in zip(hist, hist[1:]):
                        if a["max"] and b["max"] and b["t"] - a["t"] <= 180 and \
                                100.0 * (b["pts"] / b["max"] - a["pts"] / a["max"]) >= 50:
                            row["flags"].append("jump +%d%% in %d min" % (
                                round(100.0 * (b["pts"] / b["max"] - a["pts"] / a["max"])), max(1, (b["t"] - a["t"]) // 60)))
                            break
                    row["checks"] = len(hist)
                elif s["lesson"] and self.check_step(self.lesson(s["lesson"])) is not None:
                    row["flags"].append("no result")
            for ev in s.get("events", []):
                if ev.get("kind") == "second_pc" and ev.get("name") == n:
                    row["flags"].append("tried to sign in on PC %s too" % num(ev["pc"]))
            if "pl" in o:
                row["pl"], row["pl_set"] = o["pl"], True
            if "ua" in o:
                row["ua"], row["ua_set"] = o["ua"], True
            if o.get("note"):
                row["note"] = o["note"]
            row["flags"] = list(dict.fromkeys(row["flags"]))
            out.append(row)
        return out

    def view(self, s):
        rows = self.rows(s)
        pcs_in_use = [pc for pc in s["pcs"] if pc != "-"]
        return {"id": s["id"], "klasa": s["klasa"], "lesson": s["lesson"], "lesson_title": s["lesson_title"],
                "profile": s["profile"], "start": s["start"], "end": s["end"],
                "active": self.book.get("active") == s["id"], "rows": rows,
                "present": sum(1 for r in rows if r["present"]), "total": len(rows), "pcs": pcs_in_use,
                "has_check": bool(s["lesson"]) and self.check_step(self.lesson(s["lesson"])) is not None}

    def summary(self):
        with self.lock:
            hist = []
            for s in reversed(self.book["sessions"][-300:]):
                hist.append({"id": s["id"], "klasa": s["klasa"], "lesson_title": s["lesson_title"],
                             "start": s["start"], "end": s["end"],
                             "present": sum(len(e["names"]) for e in s["pcs"].values())})
            a = self.active()
            return {"classes": self.classes, "config": self.config,
                    "active": self.view(a) if a else None, "history": hist}

    def csv(self, sid):
        with self.lock:
            s = self.session(sid)
            if not s:
                raise ValueError("No such lesson")
            rows = self.rows(s)
        buf = io.StringIO()
        w = csv.writer(buf, delimiter=";")
        day = time.strftime("%Y-%m-%d %H:%M", time.localtime(s["start"]))
        w.writerow(["Klasa", s["klasa"], "Lekcja", s["lesson_title"], "Data", day])
        w.writerow(["Nr", "Uczeń", "Obecność", "Komputer", "Punkty", "%", "Ocena 1-6", "Ocena 1-12", "Uwagi"])
        for r in rows:
            w.writerow([r["nr"], r["name"], "obecny" if r["present"] else "nieobecny", num(r.get("pc", "")),
                        "%s/%s" % (r["pts"], r["max"]) if "pts" in r else "", r.get("pct", ""),
                        r.get("pl", ""), r.get("ua", ""), "; ".join(r["flags"] + ([r["note"]] if r.get("note") else []))])
        return "﻿" + buf.getvalue()


def num(pc):
    m = re.search(r"(\d+)$", pc or "")
    return str(int(m.group(1))) if m else (pc or "")
