#!/usr/bin/env python3
"""Self-test of the Class Cloud on the Mac: starts chmura.py on a spare port with an empty
data folder, plays made-up students (perfect, sloppy, lazy) and compares their points.
Run: python3 lessons/chmura/test_chmura.py   Last line: "test chmura: N/M ok"."""
import http.cookiejar
import json
import os
import subprocess
import sys
import tempfile
import time
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
PORT = 18779
BASE = "http://127.0.0.1:%d" % PORT


def client():
    op = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(http.cookiejar.CookieJar()))

    def call(path, body=None, raw=None):
        data = raw if raw is not None else (json.dumps(body).encode() if body is not None else None)
        r = op.open(urllib.request.Request(BASE + path, data=data, method="POST" if data is not None else "GET"))
        b = r.read()
        try:
            return json.loads(b)
        except ValueError:
            return b
    return call


def named(items, name):
    return next(x["id"] for x in items if x["name"] == name)


GOOD = ("1. Tomorrow we are going on a trip to Krakow. Take sandwiches and a warm jacket with you.\n"
        "2. Pies śpi pod stołem, a kot bawi się w ogrodzie.\n3. Jutro będzie padać, więc nie zapomnij parasola.")
ORIGINALS = ("Jutro jedziemy na wycieczkę do Krakowa. Weź ze sobą kanapki i ciepłą kurtkę.\n"
             "Der Hund schläft unter dem Tisch und die Katze spielt im Garten.\n"
             "Mañana va a llover, así que no olvides tu paraguas.")


def perfect(c, other):
    d = c("/api/list?view=drive")["items"]
    sh = c("/api/list?view=shared")["items"]
    f = c("/api/new", {"kind": "folder", "name": "Projekt"})["ok"]
    c("/api/upload?name=zdj%C4%99cie%20-%20wycieczka.jpg&parent=" + f, raw=b"\xff\xd8 test")
    doc = c("/api/new", {"kind": "doc", "name": "Tłumaczenia", "parent": f})["ok"]
    c("/api/save", {"id": doc, "text": GOOD + "\n4. To have flies in your nose = to be in a bad mood"})
    c("/api/share", {"id": doc, "users": {other: "edit"}, "link": False})
    c("/api/comment", {"id": named(sh, "Ankieta klasy"), "text": "WF"})
    c("/api/revert", {"id": named(d, "Wiersz"), "i": 0})
    c("/api/restore", {"id": c("/api/list?view=trash")["items"][0]["id"]})
    c("/pobierz?id=" + named(sh, "Plakat - dzień otwarty.png"))
    c("/api/quiz", {"answers": [0, 1, 2, 0, 1, 0]})


def sloppy(c, other):
    d = c("/api/list?view=drive")["items"]
    sh = c("/api/list?view=shared")["items"]
    c("/api/new", {"kind": "folder", "name": "Проект"})
    c("/api/upload?name=IMG_2041.PNG", raw=b"\x89PNG test")                     # not in the folder
    doc = c("/api/new", {"kind": "doc", "name": "Dokument bez tytułu"})["ok"]
    c("/api/save", {"id": doc, "text": GOOD.upper()})
    c("/api/share", {"id": named(d, "Wiersz"), "users": {}, "link": True})      # shared another file by link
    c("/api/comment", {"id": named(sh, "Teksty do tłumaczenia"), "text": "x"})  # view only: refused
    c("/api/comment", {"id": doc, "text": "Matematyka"})                        # comment in own doc
    c("/api/save", {"id": named(d, "Wiersz"), "text": "Zima w mieście\n\nŚnieg na dachach, śnieg na drzewach,\nDzieci lepią w parku bałwana"})
    c("/api/quiz", {"answers": [0, 0, 0, 0, 0, 0]})


def lazy(c, other):
    doc = c("/api/new", {"kind": "doc", "name": "Tłumaczenia"})["ok"]
    c("/api/save", {"id": doc, "text": ORIGINALS})


CASES = [
    ("nothing done", lambda c, o: None, 0, None, []),
    ("perfect", perfect, 11, 6, []),
    ("sloppy (Cyrillic folder, other names, typed poem)", sloppy, 9, 3,
     ["zdjęcie poza folderem", "ma nazwę", "komentarz w"]),
    ("lazy (originals pasted, no translations)", lazy, 1, None, []),
]


def main():
    tmp = tempfile.mkdtemp(prefix="chmura-test-")
    env = dict(os.environ, CHMURA_DIR=tmp, CHMURA_PORT=str(PORT))
    srv = subprocess.Popen([sys.executable, os.path.join(HERE, "chmura.py")], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.STDOUT)
    ok = 0
    try:
        for _ in range(50):
            try:
                urllib.request.urlopen(BASE + "/api/wynik", timeout=0.3)
                break
            except OSError:
                time.sleep(0.1)
        friend = client()
        friend("/api/login", {"name": "Kolega Testowy"})
        fid = friend("/api/state")["me"]
        for i, (name, play, want, quiz, notes) in enumerate(CASES):
            c = client()
            c("/api/login", {"name": "Uczeń " + ["Adamski", "Borowski", "Czarnecki", "Dudek"][i]})
            play(c, fid)
            me = c("/api/state")["me"]
            import importlib.util
            spec = importlib.util.spec_from_file_location("chm", os.path.join(HERE, "chmura.py"))
            m = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(m)
            m.db = json.load(open(os.path.join(tmp, "chmura.json"), encoding="utf-8"))
            p, ns, bonus = m.points(me)
            q = m.quiz_score(me)
            got = sum(p.values())
            good = got == want and q == quiz and all(any(n in x for x in ns) for n in notes)
            ok += good
            print("%s  %s: %d/11 quiz %s notes %s%s" % ("ok  " if good else "FAIL", name, got, q, ns,
                                                       "" if good else "  (expected %d, quiz %s, notes %s; missing %s)" % (
                                                           want, quiz, notes, [k for k, v in p.items() if not v])))
    finally:
        srv.terminate()
    print("test chmura: %d/%d ok" % (ok, len(CASES)))


if __name__ == "__main__":
    main()
