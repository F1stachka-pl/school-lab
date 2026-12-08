#!/usr/bin/env python3
"""Classroom admin panel server.

Runs on the teacher's Mac (Python 3.9+, standard library only).
Talks to every Windows 10 PC over SSH (user `labadmin`, key in data/id_ed25519)
and runs `labctl` there (C:/ProgramData/labctl). Open http://localhost:8765 in a browser.
"""
import atexit
import base64
import getpass
import gzip
import hashlib
import hmac
import ipaddress
import json
import os
import platform
import re
import secrets
import shutil
import signal
import socket
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from http.cookiejar import CookieJar
from concurrent.futures import ThreadPoolExecutor
from http import HTTPStatus
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ROOT = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(ROOT, "data")
WEB = os.path.join(ROOT, "web")
AGENT = os.path.join(ROOT, "agent")
FILES = os.path.join(ROOT, "files")
import journal as journal_mod

PORT = int(os.environ.get("LAB_PORT", "8765"))
KEY = os.path.join(DATA, "id_ed25519")
KNOWN = os.path.join(DATA, "known_hosts")
CONFIG = os.path.join(DATA, "config.json")
HOSTS = os.path.join(DATA, "hosts.json")
LAYOUT = os.path.join(DATA, "layout.json")
APPS_DIR = os.path.join(FILES, "apps")       # programs added in Setup > Programs
APPS = os.path.join(DATA, "apps.json")
SHARE_DIR = os.path.join(FILES, "share")     # files sent to student desktops
SNIPPETS = os.path.join(DATA, "snippets.json")
LESSONS = os.path.join(ROOT, "lessons")       # lessons/<id>/lesson.json + step scripts
POLL_SECONDS = 5
# A PC counts as offline only when neither SSH nor its heartbeat answered for this long.
# One slow or lost poll over Wi-Fi no longer makes it vanish from the panel.
OFFLINE_AFTER = 45
AGENT_FILES = {"labctl.ps1", "user-task.ps1", "optimize.ps1", "extra.ps1"}
# Windows OpenSSH runs commands through cmd.exe; labctl.cmd starts labctl.ps1.
LABCTL = "C:\\ProgramData\\labctl\\labctl.cmd "
STATIC_TYPES = {".html": "text/html; charset=utf-8", ".js": "text/javascript; charset=utf-8",
                ".css": "text/css; charset=utf-8", ".svg": "image/svg+xml"}

state_lock = threading.Lock()
config = {}
hosts = {}       # name -> {name, ip, mac, added}
layout = {"cols": 5, "aisle": 0, "seats": {}}  # room plan: desk positions
apps = []        # [{id, name, kind, args, size, sha256, added}], file in APPS_DIR/<id>.<kind>
status = {}      # name -> {online, seen, ...labctl status}
jobs = []        # newest last
sessions = set()
# Short link http://<mac>:8765/setup works without the token until this time.
# Opening Setup in the panel opens it for SETUP_OPEN_SECONDS.
setup_open_until = 0.0
SETUP_OPEN_SECONDS = 2 * 3600
pool = ThreadPoolExecutor(max_workers=64)        # jobs (some run for hours)
JOURNAL = None   # journal.Journal: attendance and grades, made in setup()
poll_pool = ThreadPoolExecutor(max_workers=24)   # status polls: never wait behind jobs
downloads = []   # programs being downloaded from a link: [{id, name, url, got, total, error}]


# ---------------------------------------------------------------- storage

def load_json(path, default):
    try:
        with open(path) as f:
            return json.load(f)
    except (OSError, ValueError):
        return default


def save_json(path, obj):
    tmp = path + ".tmp"
    with open(tmp, "w") as f:
        json.dump(obj, f, ensure_ascii=False, indent=2)
    os.replace(tmp, path)


def hash_password(pw, salt):
    return hashlib.pbkdf2_hmac("sha256", pw.encode(), bytes.fromhex(salt), 200_000).hex()


def setup():
    os.makedirs(DATA, exist_ok=True)
    os.makedirs(FILES, exist_ok=True)
    os.chmod(DATA, 0o700)
    if not os.path.exists(KEY):
        subprocess.run(["ssh-keygen", "-t", "ed25519", "-N", "", "-C", "labctl-admin", "-f", KEY],
                       check=True, stdout=subprocess.DEVNULL)
    config.update(load_json(CONFIG, {}))
    if "token" not in config:
        config["token"] = secrets.token_urlsafe(18)
    if "password_hash" not in config:
        pw = os.environ.get("LAB_PASSWORD")
        if not pw:
            print("First run: choose a password for the panel.")
            while True:
                pw = getpass.getpass("Password: ")
                if len(pw) >= 6 and pw == getpass.getpass("Repeat: "):
                    break
                print("Passwords differ or are shorter than 6 characters.")
        config["salt"] = secrets.token_hex(16)
        config["password_hash"] = hash_password(pw, config["salt"])
    save_json(CONFIG, config)
    hosts.update(load_json(HOSTS, {}))
    layout.update(load_json(LAYOUT, {}))
    os.makedirs(APPS_DIR, exist_ok=True)
    apps.extend(load_json(APPS, []))
    os.makedirs(SHARE_DIR, exist_ok=True)
    global JOURNAL
    JOURNAL = journal_mod.Journal(DATA, {"lessons": load_lessons, "host_info": host_info, "run_check": journal_check})


def lan_addresses():
    """Addresses the PCs can use to reach this Mac."""
    out = []
    if platform.system() == "Darwin":
        try:
            name = subprocess.run(["scutil", "--get", "LocalHostName"], capture_output=True,
                                  text=True, encoding="utf-8", errors="replace", timeout=3).stdout.strip()
            if name:
                out.append(name + ".local")
        except (OSError, subprocess.SubprocessError):
            pass
    try:
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.connect(("10.255.255.255", 1))  # no packet is sent
        out.append(s.getsockname()[0])
        s.close()
    except OSError:
        pass
    return ["%s:%d" % (a, PORT) for a in out]


# ---------------------------------------------------------------- ssh

def ssh_cmd(host, remote):
    return ["ssh", "-i", KEY,
            "-o", "BatchMode=yes", "-o", "ConnectTimeout=6",
            "-o", "StrictHostKeyChecking=accept-new", "-o", "UserKnownHostsFile=" + KNOWN,
            "-o", "ControlMaster=auto", "-o", "ControlPath=/tmp/labctl-%C", "-o", "ControlPersist=120",
            "-o", "ServerAliveInterval=5", "-o", "ServerAliveCountMax=3",
            "labadmin@" + host["ip"], remote]


def ssh_run(host, remote, timeout=20):
    try:
        p = subprocess.run(ssh_cmd(host, remote), capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=timeout)
        return p.returncode, p.stdout, p.stderr
    except subprocess.TimeoutExpired:
        return 124, "", "timeout"


_build_cache = {}


def agent_build():
    """Short hash of the agent files. A PC reporting another build gets updated."""
    names = sorted(AGENT_FILES | {"bootstrap.ps1"})
    key = tuple(os.path.getmtime(os.path.join(AGENT, n)) for n in names)
    if _build_cache.get("key") != key:
        h = hashlib.sha256()
        for n in names:
            with open(os.path.join(AGENT, n), "rb") as f:
                h.update(n.encode() + b"\0" + f.read())
        _build_cache.update(key=key, build=h.hexdigest()[:12])
    return _build_cache["build"]


# Live screens: while the panel shows Screens, each PC pushes a JPEG about once a second
# (agent user-task.ps1 "stream"). Kept in memory only.
screen_cache = {}    # name -> (time, bytes, content type)
screen_wanted = {}   # name -> when the panel last asked for this screen
screen_hd = {}       # name -> when the panel last showed this screen enlarged
ssh_shot_at = {}     # name -> last fallback screenshot over SSH (old agents)
SCREEN_FRESH = 6     # seconds a pushed picture counts as live


def screen_key_ok(name, key):
    h = hosts.get(name)
    return bool(h and h.get("screen_key") and key and hmac.compare_digest(str(h["screen_key"]), key))


AUTO_UPDATE_EVERY = 600   # seconds between automatic update attempts for one PC
auto_update_at = {}


# Switch changes the teacher made (internet, installs, allowed sites, student access) while
# the command is still on its way: name -> {job id: {"fields": ..., "done": end time or 0}}.
# "net on" takes 8-15 s per PC, and a status poll that started before the command answers
# with the old value. Without this the switch jumped back to Off and the PC showed
# "No internet" although the internet was coming on.
expected = {}


def expected_fields(action, args):
    simple = {"net_on": {"net": "on"}, "net_off": {"net": "off"},
              "apps_allow": {"lock": "off"}, "apps_block": {"lock": "on"}}
    if action in simple:
        return simple[action]
    if action == "whitelist":
        doms = [d.strip().lower() for d in re.split(r"[\s,]+", str(args.get("domains", ""))) if d.strip()]
        return {"whitelist": " ".join(doms[:50])}
    if action == "restrict" and str(args.get("key", "")) in RESTRICT_KEYS:
        return {"restrict": {str(args["key"]): bool(args.get("blocked"))}}
    return None


def apply_expected(name, st, since=None):
    """Lays the expected values over st. With since (a poll's start time), entries whose
    command ended before that poll began are dropped: the poll already saw their result."""
    jobs_ = expected.get(name)
    if not jobs_:
        return
    for jid, e in list(jobs_.items()):
        if since is not None and e["done"] and e["done"] < since:
            del jobs_[jid]
            continue
        for k, v in e["fields"].items():
            if k == "restrict":
                st["restrict"] = dict(st.get("restrict") or {}, **v)
            else:
                st[k] = v
    if not jobs_:
        expected.pop(name, None)


def poll_host(name):
    host = hosts.get(name)
    if not host:
        return
    started = time.time()
    rc, out, _err = ssh_run(host, LABCTL + "status", timeout=25)
    update = False
    now = time.time()
    with state_lock:
        st = status.setdefault(name, {})
        ok = False
        if rc == 0:
            try:
                st.update(json.loads(out.strip().splitlines()[-1]))
                apply_expected(name, st, since=started)
                ok = True
            except (ValueError, IndexError):
                pass
        if ok:
            st.update(seen=now, fails=0, ssh=True)
            st.pop("agent_error", None)
        else:
            st["fails"] = st.get("fails", 0) + 1
            if st["fails"] >= 2:
                st["ssh"] = False
            # SSH connected but labctl failed: the agent itself is broken, update it.
            if rc not in (124, 255):
                st["agent_error"] = True
        st["online"] = ok or rc not in (124, 255) or now - max(st.get("seen", 0), st.get("hb", 0)) < OFFLINE_AFTER
        if (ok or st.get("agent_error")) and (st.get("build") != agent_build() or st.get("agent_error")) \
                and now - auto_update_at.get(name, 0) > AUTO_UPDATE_EVERY:
            auto_update_at[name] = now
            update = True
    if update:   # the agent files on this Mac changed: bring the PC up to date
        queue_auto_update(name)


auto_update_queue = set()


def queue_auto_update(name):
    """Collects PCs for a few seconds, then updates them in one job: after the agent changes,
    20 PCs show up in Activity as one "Update agent" entry instead of 20."""
    with state_lock:
        first = not auto_update_queue
        auto_update_queue.add(name)
    if first:
        def flush():
            with state_lock:
                names = sorted(auto_update_queue)
                auto_update_queue.clear()
            if names:
                start_job("agent_update", names, {"auto": True})
        threading.Timer(4, flush).start()


poll_busy = set()
poll_last = {}
poll_again = set()   # a forced poll came while one was running: poll once more after it


def poll_done(name):
    with state_lock:
        poll_busy.discard(name)
        poll_last[name] = time.time()
        again = name in poll_again
        poll_again.discard(name)
    if again:
        request_poll(name, force=True)


def request_poll(name, force=False):
    """Polls one PC unless a poll for it is already running. Each PC has its own rhythm:
    one slow PC never delays the others. A forced poll during a running one is not lost:
    the running poll may have read the PC before a command changed it."""
    with state_lock:
        if name in poll_busy:
            if force:
                poll_again.add(name)
            return
        if not force and time.time() - poll_last.get(name, 0) < POLL_SECONDS:
            return
        poll_busy.add(name)

    def run():
        try:
            poll_host(name)
        finally:
            poll_done(name)
    poll_pool.submit(run)


def poller():
    while True:
        try:
            with state_lock:
                names = list(hosts)
            for n in names:
                request_poll(n)
            if JOURNAL:
                JOURNAL.tick()
        except Exception as e:   # one bad moment must not stop polling for good
            print("poller: %r" % e, flush=True)
        time.sleep(1)


def heartbeat(name, body, ip):
    """Every 10 s each PC says it is alive (agent extra.ps1, over HTTP). It keeps the PC
    online while SSH polls are slow, and reports a new IP address at once. The address is
    the one the request came from, never what the body says: the screen key is readable in
    the student's session, so a student must not be able to point the panel elsewhere."""
    now = time.time()
    run = ""
    with state_lock:
        host = hosts.get(name)
        if not host:
            return {"ok": False}
        try:
            ipaddress.ip_address(ip)
        except ValueError:
            ip = ""
        moved = ip and ip != host.get("ip")
        if moved:
            subprocess.run(["ssh-keygen", "-R", ip, "-f", KNOWN], capture_output=True)
            for other in [n for n, h in hosts.items() if h["ip"] == ip and n != name]:
                hosts[other]["ip"] = ""
            host["ip"] = ip
            mac = str(body.get("mac", "")).lower()
            if re.match(r"^([0-9a-f]{2}:){5}[0-9a-f]{2}$", mac):
                host["mac"] = mac
            save_json(HOSTS, hosts)
        st = status.setdefault(name, {})
        was_online = st.get("online")
        st["hb"] = now
        st["online"] = True
        if "user" in body:
            st["user"] = str(body.get("user", ""))[:64]
        # SSH is not getting through: let the PC update its agent by itself.
        if body.get("build") and body.get("build") != agent_build() and not st.get("ssh", True) \
                and now - auto_update_at.get(name, 0) > AUTO_UPDATE_EVERY:
            auto_update_at[name] = now
            run = "self-update"
        elif JOURNAL and JOURNAL.wants_signin(name, st.get("user")):
            run = "signin"
    if moved or not was_online:
        request_poll(name, force=True)
    return {"ok": True, "run": run} if run else {"ok": True}


# ---------------------------------------------------------------- actions

DOMAIN_RE = re.compile(r"^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$")
RESTRICT_KEYS = ("settings", "terminal", "taskmgr", "regedit", "run", "winkeys", "usb")
URL_RE = re.compile(r"^https?://[^\s\"'<>^`{|}\\]+$")


def ps_command(script):
    """A PowerShell script as one command line for the Windows SSH shell (cmd.exe).
    Encoded, so no quoting can break it. Runs as the panel's admin account."""
    data = base64.b64encode(script.encode("utf-16-le")).decode()
    cmd = "powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand " + data
    if len(cmd) <= 8000:
        return cmd
    # Long script: gzip + Base64 (only A-Z a-z 0-9 + / =, safe inside cmd.exe quotes),
    # unpacked by a short stub. cmd.exe allows 8,191 characters per line.
    blob = base64.b64encode(gzip.compress(script.encode("utf-8"))).decode()
    cmd = ('powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command "'
           "$z=[IO.Compression.GZipStream]::new([IO.MemoryStream]::new([Convert]::FromBase64String('%s')),"
           "[IO.Compression.CompressionMode]::Decompress);"
           "& ([scriptblock]::Create([IO.StreamReader]::new($z,[Text.Encoding]::UTF8).ReadToEnd()))\"" % blob)
    if len(cmd) <= 8000:
        return cmd
    # Longer still (lessons with the shared check helpers and self-tests): the script goes
    # through SSH standard input as Base64, a short stub reads and runs it.
    stub = ('powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command "'
            "$t=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String([Console]::In.ReadToEnd().Trim()));"
            "& ([scriptblock]::Create($t))\"")
    return StdinCommand(stub, base64.b64encode(script.encode("utf-8")).decode())


class StdinCommand(str):
    """A remote command line that also has text for the command's standard input."""
    def __new__(cls, cmd, stdin):
        obj = super().__new__(cls, cmd)
        obj.stdin = stdin
        return obj


# Everything a script prints, including errors and Write-Host, comes back as plain text.
PS_WRAP = """$ProgressPreference = 'SilentlyContinue'
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch { }
$global:LabOk = $true
try {
  & {
%s
  } *>&1 | ForEach-Object { if ($_ -is [System.Management.Automation.ErrorRecord]) { $global:LabOk = $false }; $_ } | Out-String -Stream -Width 4000
} catch { $global:LabOk = $false; Write-Output ('ERROR: ' + $_.Exception.Message) }
if (-not $global:LabOk) { exit 1 }
exit 0
"""

# Same, but only an exception counts as failure: native tools that write to stderr
# (icacls, reg, schtasks) do not fail an agent update.
PS_WRAP_LENIENT = PS_WRAP.replace("if ($_ -is [System.Management.Automation.ErrorRecord]) { $global:LabOk = $false }; ", "")
assert PS_WRAP_LENIENT != PS_WRAP

# Reads the panel address and token the PC was set up with.
PS_CONF = """$c = Get-Content 'C:\\ProgramData\\labctl\\config.json' -Raw | ConvertFrom-Json
$student = if ($c.student) { [string]$c.student } else { 'student' }
"""

# Agent update that does not need labctl.ps1: works even when the installed agent is broken.
PS_UPDATE = PS_CONF + """[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$t = (Invoke-WebRequest -UseBasicParsing -Uri ($c.server + '/bootstrap.ps1?t=' + $c.token) -TimeoutSec 120).Content
& ([scriptblock]::Create($t)) update
"""

PS_SEND_FILE = PS_CONF + """$u = Get-LocalUser -Name $student
$p = (Get-CimInstance Win32_UserProfile -Filter ("SID='" + $u.SID.Value + "'")).LocalPath
if (-not $p) { throw ($student + ' has never signed in on this PC') }
$desk = Join-Path $p 'Desktop'
$name = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('%s'))
$src = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('%s'))
$rules = @()
if ($src.StartsWith('/')) { $src = $c.server + $src + '?t=' + $c.token }
else {   # from the internet: open it for this download if the panel switched it off
  $rules = @(Get-NetFirewallRule -Group 'labctl' -ErrorAction SilentlyContinue | Where-Object { $_.Enabled -eq 'True' })
  if ($rules.Count) { $rules | Disable-NetFirewallRule }
}
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$dest = Join-Path $desk $name
try { Invoke-WebRequest -UseBasicParsing -Uri $src -OutFile $dest -TimeoutSec 3600 }
finally { if ($rules.Count) { $rules | Enable-NetFirewallRule } }
Write-Output ('saved ' + $dest + ' (' + [math]::Round((Get-Item $dest).Length / 1MB, 1) + ' MB)')
"""


def load_lessons():
    """Lessons from lessons/<id>/lesson.json. A step runs a script from the same folder;
    "#HEAD", "#TIME" and "#SCAN" lines in it are replaced by _head.ps1, _time.ps1, _scan.ps1."""
    out = []
    for lid in sorted(os.listdir(LESSONS)) if os.path.isdir(LESSONS) else []:
        meta = load_json(os.path.join(LESSONS, lid, "lesson.json"), None)
        if re.match(r"^[a-z0-9-]+$", lid) and isinstance(meta, dict) and not meta.get("hidden"):
            meta["id"] = lid
            out.append(meta)
    return out


def lesson_script(lid, step):
    lesson = next((l for l in load_lessons() if l["id"] == lid), None)
    if not lesson or not isinstance(step, int) or not 0 <= step < len(lesson.get("steps", [])):
        raise ValueError("No such lesson step")
    name = lesson["steps"][step].get("script", "")
    if not re.match(r"^[A-Za-z0-9_.-]+\.ps1$", name):
        raise ValueError("This step has no script")
    folder = os.path.join(LESSONS, lid)

    def read(n):
        try:
            with open(os.path.join(folder, n), encoding="utf-8") as f:
                return f.read()
        except OSError:
            raise ValueError("Lesson file missing: %s/%s" % (lid, n))
    return expand_script(lid, read(name), read)


def expand_script(lid, text, read, depth=0):
    """#HEAD, #TIME and #SCAN become the lesson's _head.ps1, _time.ps1, _scan.ps1; #LIB becomes
    lessons/_lib.ps1 (helpers for checks that forgive typos). A self-test pulls in another
    lesson's step with "#INCLUDE <lesson>/<script> AS $Name": $Name = { the step, with its own #HEAD }."""
    for tag, part in (("#HEAD\n", "_head.ps1"), ("#TIME\n", "_time.ps1"), ("#SCAN\n", "_scan.ps1")):
        if tag in text:
            text = text.replace(tag, read(part))
    if "#LIB\n" in text:
        with open(os.path.join(LESSONS, "_lib.ps1"), encoding="utf-8") as f:
            text = text.replace("#LIB\n", f.read() + "\n")

    def include(m):
        other, script, var = m.group(1), m.group(2), m.group(3)
        if depth > 1 or not os.path.isfile(os.path.join(LESSONS, other, script)):
            raise ValueError("Lesson file missing: %s/%s" % (other, script))

        def read_other(n):
            with open(os.path.join(LESSONS, other, n), encoding="utf-8") as f:
                return f.read()
        return "%s = {\n%s\n}" % (var, expand_script(other, read_other(script), read_other, depth + 1))
    text = re.sub(r"^#INCLUDE ([a-z0-9-]+)/([A-Za-z0-9_.-]+\.ps1) AS (\$[A-Za-z]+)[ \t]*$", include, text, flags=re.M)
    return text.strip()


# Lesson helpers that run on the Mac, such as the class mail: lesson.json "service" is
# {"script": "poczta.py", "port": 8770, "teacher": "/nauczyciel?k={key}", "data": "poczta.json"}.
# The panel starts the helper when a step of that lesson or its teacher page needs it,
# and stops it when the panel quits. A helper already started by hand is used as it is.
services = {}
service_lock = threading.Lock()


def port_open(port):
    try:
        with socket.create_connection(("127.0.0.1", port), timeout=0.5):
            return True
    except OSError:
        return False


def ensure_service(lesson):
    svc = lesson.get("service")
    if not isinstance(svc, dict):
        return None
    port, script = int(svc.get("port", 0)), str(svc.get("script", ""))
    if not (1024 < port < 65536 and re.match(r"^[A-Za-z0-9_.-]+\.py$", script)):
        raise ValueError("Bad service in lesson %s" % lesson["id"])
    with service_lock:
        if port_open(port):
            return svc
        log = open(os.path.join(DATA, "service-%s.log" % lesson["id"]), "a")
        proc = subprocess.Popen([sys.executable, os.path.join(LESSONS, lesson["id"], script)], cwd=ROOT,
                                stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT)
        log.close()
        services[lesson["id"]] = proc
        for _ in range(60):
            if port_open(port):
                return svc
            if proc.poll() is not None:
                break
            time.sleep(0.1)
    raise ValueError("%s did not start: see data/service-%s.log" % (script, lesson["id"]))


def stop_services():
    for proc in services.values():
        if proc.poll() is None:
            proc.terminate()


def service_url(lesson, host_header):
    """Teacher page of the lesson helper, on the address the teacher used to open the panel."""
    svc = ensure_service(lesson)
    if not svc:
        raise ValueError("This lesson has no teacher page")
    path = str(svc.get("teacher", "/"))
    if "{key}" in path:
        key = load_json(os.path.join(DATA, str(svc.get("data", ""))), {}).get("key", "")
        path = path.replace("{key}", urllib.parse.quote(str(key)))
    host = re.sub(r":\d+$", "", host_header or "") or "localhost"
    if not re.match(r"^[A-Za-z0-9.\-\[\]:]+$", host):
        host = "localhost"
    return "http://%s:%d%s" % (host, int(svc["port"]), path)


def guide_html(lesson):
    """lessons/<id>/guide.md as a page. A ```board block is the text for the board or projector."""
    try:
        with open(os.path.join(LESSONS, lesson["id"], "guide.md"), encoding="utf-8") as f:
            md = f.read()
    except OSError:
        raise ValueError("This lesson has no guide")
    import html as _h

    def inline(t):
        t = _h.escape(t)
        t = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", t)
        return re.sub(r"`([^`]+)`", r"<code>\1</code>", t)
    out, lst, code = [], None, None
    for line in md.splitlines():
        if code is not None:
            if line.startswith("```"):
                out.append('<pre class="%s">%s</pre>' % (code[0], _h.escape("\n".join(code[1]))))
                code = None
            else:
                code[1].append(line)
            continue
        m = re.match(r"^(\s*)([-*]|\d+\.)\s+(.*)", line)
        if lst and not m:
            out.append("</%s>" % lst)
            lst = None
        if line.startswith("```"):
            code = ("board" if "board" in line else "code", [])
        elif re.match(r"^#{1,3} ", line):
            n = len(line.split(" ")[0])
            out.append("<h%d>%s</h%d>" % (n, inline(line[n + 1:]), n))
        elif m:
            kind = "ol" if m.group(2)[0].isdigit() else "ul"
            if lst != kind:
                if lst:
                    out.append("</%s>" % lst)
                out.append("<%s>" % kind)
                lst = kind
            out.append("<li>%s</li>" % inline(m.group(3)))
        elif line.strip() == "---":
            out.append("<hr>")
        elif line.strip():
            out.append("<p>%s</p>" % inline(line))
    if lst:
        out.append("</%s>" % lst)
    return GUIDE_PAGE % {"title": _h.escape(lesson.get("title", lesson["id"])), "body": "\n".join(out)}


GUIDE_PAGE = """<!doctype html><html><head><meta charset="utf-8"><title>%(title)s: guide</title><style>
body{font:17px -apple-system,Helvetica,Arial,sans-serif;max-width:900px;margin:24px auto;padding:0 20px;color:#1d1d1f;line-height:1.5}
@media (prefers-color-scheme:dark){body{background:#1c1c1e;color:#f2f2f7}pre{background:#2c2c2e!important}}
h1{font-size:28px}h2{font-size:22px;margin-top:28px}code{background:#8882;padding:1px 5px;border-radius:4px}
pre{background:#f2f2f7;padding:14px 16px;border-radius:10px;overflow:auto;font:15px Menlo,monospace}
pre.board{font-size:19px;border-left:5px solid #0a84ff}
.bar{position:sticky;top:0;padding:8px 0;background:inherit}button{font:inherit;padding:7px 16px;border-radius:18px;border:1px solid #0a84ff;background:#0a84ff;color:#fff;cursor:pointer}
body.proj{max-width:none;margin:0;background:#fff;color:#000}body.proj>*:not(pre.board):not(.bar){display:none}
body.proj pre.board{font-size:min(3.3vw,46px);background:#fff!important;color:#000;border:0;line-height:1.45;margin:2vh 3vw}
</style></head><body><div class="bar"><button onclick="document.body.classList.toggle('proj')">Board on projector / back</button></div>
<h1>%(title)s</h1>
%(body)s
</body></html>"""


def b64(text):
    return base64.b64encode(text.encode()).decode()


def build_remote(action, args):
    lab = LABCTL
    simple = {
        "net_on": lab + "net on", "net_off": lab + "net off",
        "apps_allow": lab + "lock off", "apps_block": lab + "lock on",
        "logout": lab + "logout", "reset": lab + "reset", "snapshot": lab + "snapshot",
        "update": lab + "update", "agent_update": ps_command(PS_WRAP_LENIENT % PS_UPDATE),
        "reboot": lab + "reboot", "poweroff": lab + "poweroff",
        "close_apps": lab + "close-apps", "unblank": lab + "blank off",
    }
    if action in simple:
        return simple[action]
    if action == "apps_sync":
        # Send installs only the chosen program; Remove uninstalls and installs nothing.
        if args.get("remove"):
            return lab + "sync-apps removals"
        aid = str(args.get("id", ""))
        return lab + "sync-apps retry" + (" " + aid if re.match(r"^[0-9a-f]{8}$", aid) else "")
    if action == "msg":
        text = str(args.get("text", "")).strip()[:500]
        if not text:
            raise ValueError("Message is empty")
        # Base64 survives cmd.exe quoting and any language.
        return lab + "msg " + b64(text)
    if action == "blank":
        return lab + "blank on " + b64(str(args.get("text", "")).strip()[:300] or " ")
    if action == "open_url":
        url = str(args.get("url", "")).strip()
        if url and "://" not in url:
            url = "https://" + url
        url = urllib.parse.quote(url, safe=":/?#[]@!$&'()*+,;=%-._~")
        if not URL_RE.match(url):
            raise ValueError("Enter a web address, for example scratch.mit.edu")
        return lab + "open-url " + b64(url)
    if action == "restrict":
        key = str(args.get("key", ""))
        if key not in RESTRICT_KEYS:
            raise ValueError("Unknown setting")
        return lab + "restrict %s %s" % (key, "on" if args.get("blocked") else "off")
    if action == "exec":
        script = str(args.get("script", "")).strip()
        if not script:
            raise ValueError("The command is empty")
        if args.get("shell") == "cmd":
            line = " & ".join(l.strip() for l in script.splitlines() if l.strip())
            return "chcp 65001 >nul & " + line
        return ps_command(PS_WRAP % script)
    if action == "lesson":
        lesson = next((l for l in load_lessons() if l["id"] == str(args.get("lesson", ""))), None)
        if lesson:
            ensure_service(lesson)   # e.g. the class mail must run before the PCs open it
        return ps_command(PS_WRAP % lesson_script(str(args.get("lesson", "")), args.get("step")))
    if action == "send_file":
        name = re.sub(r'[\\/:*?"<>|\x00-\x1f]', "_", str(args.get("name", "")))[:120].strip(". ")
        src = str(args.get("src", ""))
        if not name or not (src.startswith("/share/") or URL_RE.match(src)):
            raise ValueError("No file")
        return ps_command(PS_WRAP % (PS_SEND_FILE % (b64(name), b64(src))))
    if action == "whitelist":
        doms = [d.strip().lower() for d in re.split(r"[\s,]+", str(args.get("domains", ""))) if d.strip()]
        bad = [d for d in doms if not DOMAIN_RE.match(d)]
        if bad:
            raise ValueError("Invalid domain: " + ", ".join(bad))
        return lab + "whitelist " + " ".join(doms[:50])
    raise ValueError("Unknown action")


# Default 30 s. Internet and allowed sites need more: PowerShell alone takes 5 s to start
# on a slow PC, "net off" resolves every allowed site, and 20 PCs share one Wi-Fi.
LONG_ACTIONS = {"apps_sync": 7200, "update": 7200, "agent_update": 900, "reset": 180, "snapshot": 300,
                "apps_block": 120, "apps_allow": 120, "net_on": 120, "net_off": 120, "whitelist": 120, "exec": 900, "send_file": 3600, "restrict": 120,
                "close_apps": 120, "blank": 60, "unblank": 60, "open_url": 60, "lesson": 900}


# Switch changes for one PC run in the order the teacher made them. Two SSH sessions at once
# reach the agent's lock in random order: "off" then "on" clicked quickly could end Off.
ORDERED_ACTIONS = {"net_on", "net_off", "apps_allow", "apps_block", "whitelist", "restrict"}
order_cv = threading.Condition()
order_next = {}   # name -> next ticket to hand out
order_turn = {}   # name -> ticket allowed to run now


# All SSH sessions to one PC share one connection (ControlMaster), and Windows OpenSSH
# allows 10 sessions on it (MaxSessions). More commands at once failed with exit code 255.
# Jobs take at most 7 per PC; the status poll and a screenshot keep the other places.
JOBS_PER_PC = 7
pc_slots = {}


def pc_slot(name):
    with state_lock:
        if name not in pc_slots:
            pc_slots[name] = threading.BoundedSemaphore(JOBS_PER_PC)
        return pc_slots[name]


def run_on_host(job, name, remote):
    ticket = job.get("tickets", {}).get(name)
    if ticket is not None:
        with order_cv:
            order_cv.wait_for(lambda: order_turn.get(name, 0) == ticket)
    try:
        with pc_slot(name):
            run_on_host_now(job, name, remote)
    finally:
        if ticket is not None:
            with order_cv:
                order_turn[name] = ticket + 1
                order_cv.notify_all()


def run_on_host_now(job, name, remote):
    host = hosts.get(name)
    entry = job["hosts"][name]
    if not host:
        entry.update(state="fail")
        entry["log"].append("No such computer")
        return
    timeout = LONG_ACTIONS.get(job["action"], 30)
    try:
        feed = getattr(remote, "stdin", None)
        p = subprocess.Popen(ssh_cmd(host, remote), stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                             stdin=subprocess.PIPE if feed else None,
                             text=True, encoding="utf-8", errors="replace", bufsize=1)
        if feed:
            def send():
                try:
                    p.stdin.write(feed + "\n")
                    p.stdin.close()
                except OSError:
                    pass
            threading.Thread(target=send, daemon=True).start()
    except OSError as e:
        entry.update(state="fail")
        entry["log"].append(str(e))
        return
    timer = threading.Timer(timeout, p.kill)
    timer.start()
    try:
        for line in p.stdout:
            line = line.rstrip()
            if line:
                entry["log"].append(line)
                del entry["log"][:-400]
        rc = p.wait()
    finally:
        timer.cancel()
    # reboot/poweroff drop the connection: exit 255 there is expected.
    ok = rc == 0 or (job["action"] in ("reboot", "poweroff") and rc == 255)
    entry["state"] = "ok" if ok else "fail"
    if not ok:
        entry["log"].append("Exit code %d" % rc)
    # Also when the step failed: one stray PowerShell error must not cost the student the grade.
    if job["action"] == "lesson" and JOURNAL:
        try:
            JOURNAL.on_check(job, name, list(entry["log"]))
        except Exception as e:   # the journal must never break a lesson step
            print("journal: %r" % e, flush=True)
    with state_lock:
        e = expected.get(name, {}).get(job["id"])
        if e and ok:
            e["done"] = time.time()          # kept until a poll that starts later confirms it
        elif e:
            # Failed: show the value from before until the next poll (an offline PC is not polled
            # successfully, so without this it would keep the value it never got).
            del expected[name][job["id"]]
            st = status.setdefault(name, {})
            for k, v in e["prev"].items():
                if v is None:
                    st.pop(k, None)
                else:
                    st[k] = v
            apply_expected(name, st)         # other commands still on their way win
    request_poll(name, force=True)


# ---------------------------------------------------------------- programs

APP_KINDS = {".msi": "msi", ".exe": "exe", ".zip": "zip"}


def detect_silent_args(path, kind):
    """Silent install options for a known installer type; the teacher can change them."""
    if kind == "msi":
        return "/qn /norestart"
    if kind == "zip":
        return ""
    with open(path, "rb") as f:
        head = f.read(8 << 20)
    if b"Inno Setup" in head:
        return "/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP- /ALLUSERS"
    if b"Nullsoft" in head:
        return "/S /allusers"
    if b".wixburn" in head:
        return "/quiet /norestart"
    if b"InstallShield" in head:
        return '/s /v"/qn /norestart"'
    return "/S"


UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120 Safari/537.36"
MAGIC = ((b"MZ", "exe"), (b"PK", "zip"), (b"\xd0\xcf\x11\xe0", "msi"))


def itch_resolve(page):
    """Direct download link of a free itch.io game: returns (url, upload id, file name).
    Picks the Windows build when there are several."""
    jar = CookieJar()
    opener = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(jar))

    def get(url, data=None, ajax=False):
        req = urllib.request.Request(url, data=urllib.parse.urlencode(data).encode() if data is not None else None,
                                     headers={"User-Agent": UA})
        if ajax:
            req.add_header("X-Requested-With", "XMLHttpRequest")
        with opener.open(req, timeout=30) as r:
            return r.read().decode("utf-8", "replace")

    def csrf(html):
        m = re.search(r'csrf_token" (?:content|value)="([^"]+)"', html)
        if not m:
            raise ValueError("itch.io page not recognised")
        return m.group(1)

    page = page.split("?")[0].rstrip("/")
    html = get(page)
    dl = json.loads(get(page + "/download_url", {"csrf_token": csrf(html)}))
    if not dl.get("url"):
        raise ValueError("This itch.io game is not a free download")
    html2 = get(dl["url"])
    uploads = re.findall(r'data-upload_id="(\d+)"[\s\S]{0,1500}?class="name"[^>]*title="([^"]+)"', html2)
    if not uploads:
        uploads = [(u, "") for u in re.findall(r'data-upload_id="(\d+)"', html2)]
    if not uploads:
        raise ValueError("No downloads on this itch.io page")
    rank = lambda u: (0 if re.search(r"win|\.exe|\.msi", u[1], re.I) else 1 if not re.search(r"mac|osx|linux|android|apk", u[1], re.I) else 2)
    upload, fname = sorted(uploads, key=rank)[0]
    f = json.loads(get(page + "/file/%s?source=view_game&as_props=1&after_download_lightbox=true" % upload,
                       {"csrf_token": csrf(html2)}, ajax=True))
    if not f.get("url"):
        raise ValueError("itch.io gave no download link")
    return f["url"], upload, fname


def download_app(d):
    """Background download of a program from a link. The Mac keeps a copy (checksum, and a
    fallback); the PCs download it from the internet themselves."""
    tmp = os.path.join(APPS_DIR, d["id"] + ".part")
    try:
        url, extra, fname = d["url"], {}, ""
        if re.match(r"^https?://[^/]+\.itch\.io/[^/]+/?(\?.*)?$", url):
            url, upload, fname = itch_resolve(url)
            extra = {"itch_page": d["url"].split("?")[0].rstrip("/"), "itch_upload": upload}
        else:
            extra = {"web_url": url}
        req = urllib.request.Request(url, headers={"User-Agent": UA})
        digest = hashlib.sha256()
        with urllib.request.urlopen(req, timeout=60) as r:
            ctype = r.headers.get("Content-Type", "")
            if "text/html" in ctype:
                raise ValueError("The link opens a web page, not a file. Copy the direct download link.")
            d["total"] = int(r.headers.get("Content-Length") or 0)
            cd = r.headers.get("Content-Disposition", "")
            m = re.search(r"filename\*?=(?:UTF-8'')?\"?([^\";]+)", cd)
            fname = fname or (urllib.parse.unquote(m.group(1)) if m else "") or \
                urllib.parse.unquote(os.path.basename(urllib.parse.urlsplit(r.geturl()).path))
            with open(tmp, "wb") as f:
                while True:
                    if d.get("cancel"):
                        raise ValueError("Cancelled")
                    chunk = r.read(1 << 20)
                    if not chunk:
                        break
                    f.write(chunk)
                    digest.update(chunk)
                    d["got"] += len(chunk)
                    if d["got"] > 4 << 30:
                        raise ValueError("The file is larger than 4 GB")
        with open(tmp, "rb") as f:
            head = f.read(8)
        kind = next((k for magic, k in MAGIC if head.startswith(magic)), None)
        if not kind:
            raise ValueError("The file is not an EXE, MSI, or ZIP")
        stem = os.path.splitext(os.path.basename(fname))[0]
        app = {"id": d["id"], "name": d.get("name") or stem.strip()[:80] or "Program", "kind": kind,
               "size": d["got"], "added": time.time(), "sha256": digest.hexdigest()}
        app.update(extra)
        os.replace(tmp, app_path(app))
        app["args"] = d.get("args") or detect_silent_args(app_path(app), kind)
        with state_lock:
            apps.append(app)
            save_json(APPS, apps)
            downloads.remove(d)
        # No automatic install: computers get the program when the teacher presses Send.
    except Exception as e:   # shown in Setup > Programs
        d["error"] = str(e) or e.__class__.__name__
        try:
            os.remove(tmp)
        except OSError:
            pass


DEFAULT_SNIPPETS = [
    {"name": "Who is signed in", "shell": "cmd", "script": "quser"},
    {"name": "Programs running", "shell": "ps", "script": "Get-Process | Where-Object MainWindowTitle | Select-Object Name, Id, MainWindowTitle | Format-Table -AutoSize"},
    {"name": "Heaviest processes", "shell": "ps", "script": "Get-Process | Sort-Object WorkingSet64 -Descending | Select-Object -First 15 Name, Id, @{n='MB';e={[int]($_.WorkingSet64/1MB)}}, CPU | Format-Table -AutoSize"},
    {"name": "Wi-Fi signal", "shell": "cmd", "script": "netsh wlan show interfaces"},
    {"name": "Disk space", "shell": "ps", "script": "Get-PSDrive -PSProvider FileSystem | Select-Object Name, @{n='Free GB';e={[math]::Round($_.Free/1GB,1)}}, @{n='Used GB';e={[math]::Round($_.Used/1GB,1)}} | Format-Table -AutoSize"},
    {"name": "Installed programs", "shell": "ps", "script": "Get-ItemProperty 'HKLM:\\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\*', 'HKLM:\\SOFTWARE\\WOW6432Node\\Microsoft\\Windows\\CurrentVersion\\Uninstall\\*' | Where-Object DisplayName | Sort-Object DisplayName | Select-Object DisplayName, DisplayVersion | Format-Table -AutoSize"},
    {"name": "Close a program", "shell": "ps", "script": "Stop-Process -Name chrome -Force"},
    {"name": "Restart Explorer", "shell": "ps", "script": "Stop-Process -Name explorer -Force"},
    {"name": "Uptime", "shell": "ps", "script": "(Get-Date) - (Get-CimInstance Win32_OperatingSystem).LastBootUpTime"},
    {"name": "Student password", "shell": "ps", "script": "Set-LocalUser -Name student -Password (ConvertTo-SecureString 'student' -AsPlainText -Force)"},
]


def online_hosts():
    with state_lock:
        return [n for n in sorted(hosts) if status.get(n, {}).get("online")]


def app_path(app):
    return os.path.join(APPS_DIR, "%s.%s" % (app["id"], app["kind"]))


def start_job(action, names, args):
    remote = build_remote(action, args)
    job = {"id": secrets.token_hex(4), "action": action, "args": args, "started": time.time(),
           "hosts": {n: {"state": "running", "log": []} for n in names}}
    fields = expected_fields(action, args)
    with state_lock:
        jobs.append(job)
        del jobs[:-50]
        if fields:
            for n in names:
                st = status.setdefault(n, {})
                prev = {k: (dict(st.get(k) or {}) if k == "restrict" else st.get(k)) for k in fields}
                expected.setdefault(n, {})[job["id"]] = {"fields": fields, "done": 0, "prev": prev}
                apply_expected(n, st)
    if action in ORDERED_ACTIONS:
        with order_cv:
            job["tickets"] = {}
            for n in names:
                job["tickets"][n] = order_next.get(n, 0)
                order_next[n] = job["tickets"][n] + 1
    for n in names:
        pool.submit(run_on_host, job, n, remote)
    return job


def wake(names):
    sent = []
    for n in names:
        h = hosts.get(n)
        mac = (h or {}).get("mac", "")
        if not re.match(r"^([0-9a-f]{2}:){5}[0-9a-f]{2}$", mac):
            continue
        packet = b"\xff" * 6 + bytes.fromhex(mac.replace(":", "")) * 16
        targets = {"255.255.255.255"}
        try:
            targets.add(str(ipaddress.ip_network(h["ip"] + "/24", strict=False).broadcast_address))
        except ValueError:
            pass
        s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        s.setsockopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1)
        for t in targets:
            for port in (7, 9):
                try:
                    s.sendto(packet, (t, port))
                except OSError:
                    pass
        s.close()
        sent.append(n)
    return sent


def register(body):
    if not hmac.compare_digest(str(body.get("token", "")), config["token"]):
        return False, "bad token"
    name = str(body.get("name", ""))
    ip = str(body.get("ip", ""))
    mac = str(body.get("mac", "")).lower()
    if not re.match(r"^[a-z0-9-]{1,32}$", name):
        return False, "bad name"
    try:
        ipaddress.ip_address(ip)
    except ValueError:
        return False, "bad ip"
    with state_lock:
        old = hosts.get(name, {})
        if body.get("fresh") or old.get("ip") != ip:
            subprocess.run(["ssh-keygen", "-R", ip, "-f", KNOWN], capture_output=True)
        # Another PC used this IP before (DHCP): forget only its address, as heartbeat() does.
        # Dropping the whole PC lost it from the panel until it registered again (pc-02,
        # 24.11: pc-06 got its old address at 07:15). Its heartbeat brings the new address.
        for other in [n for n, h in hosts.items() if h["ip"] == ip and n != name]:
            hosts[other]["ip"] = ""
        hosts[name] = {"name": name, "ip": ip, "mac": mac, "added": old.get("added", time.time())}
        key = str(body.get("screen_key", ""))
        if re.match(r"^[A-Za-z0-9]{16,64}$", key):
            hosts[name]["screen_key"] = key
        elif old.get("screen_key"):
            hosts[name]["screen_key"] = old["screen_key"]
        save_json(HOSTS, hosts)
    request_poll(name, force=True)
    return True, "ok"


def setup_cmd(host, repair=False):
    """classroom-setup.cmd: double-click installer for a Windows PC.

    It asks for administrator rights and the computer number, then runs bootstrap.ps1
    from the first panel address that answers. The Host the file was downloaded through
    goes first, unless it is this Mac itself (localhost).
    """
    servers = []
    if re.match(r"^[A-Za-z0-9.\-:\[\]]+$", host) and not re.match(r"^(localhost|127\.|\[::1\])", host):
        servers.append(host)
    servers += [a for a in lan_addresses() if a not in servers]
    lst = ",".join("'http://%s'" % a for a in servers)
    ps = ("$ErrorActionPreference='Stop'; $t=$null; foreach ($s in @(%s)) { try { "
          "$t = irm -UseBasicParsing -TimeoutSec 10 ($s + '/bootstrap.ps1?t=%s'); break } "
          "catch { Write-Host ('Panel not reachable at ' + $s) } }; "
          "if (-not $t) { Write-Host 'Open Classroom Panel on the Mac and connect this PC to the same network.' "
          "-ForegroundColor Red; exit 2 }; "
          "& ([scriptblock]::Create($t)) %%NUM%%; if (-not $global:LabSetupDone) { exit 1 }"
          % (lst, config["token"]))
    if repair:
        # Repair: new agent; its "apply" fixes and, if needed, reinstalls OpenSSH.
        ps = ps.replace("%NUM%; if (-not $global:LabSetupDone) { exit 1 }",
                        "update; & C:\\ProgramData\\labctl\\labctl.cmd apply; "
                        "if ((Get-Service sshd).Status -ne 'Running') { Write-Host 'sshd is not running' -ForegroundColor Red; exit 1 }")
        return "\r\n".join([
            "@echo off",
            "rem Classroom Panel: repairs the agent and OpenSSH on this PC. Asks for administrator rights.",
            "setlocal",
            "net session >nul 2>&1",
            "if errorlevel 1 goto elevate",
            "title Classroom Panel repair",
            "echo.",
            "echo   Classroom Panel: repairing this computer. Takes 1-5 minutes.",
            "echo.",
            'powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "%s"' % ps,
            "if errorlevel 1 goto failed",
            "echo.",
            "echo   Done. This computer is back in the panel.",
            'if /i "%~d0"=="%SystemDrive%" (goto) 2>nul & del "%~f0"',
            "timeout /t 5 >nul",
            "exit /b 0",
            ":failed",
            "echo.",
            "echo   Repair did not finish. Take a photo of the messages above.",
            "pause",
            "exit /b 1",
            ":elevate",
            "powershell.exe -NoProfile -Command \"Start-Process -FilePath '%~f0' -Verb RunAs\"",
            "exit /b",
        ]) + "\r\n"
    lines = [
        "@echo off",
        "rem Classroom Panel: connects this Windows 10 PC to the teacher's panel.",
        "rem Double-click it, allow administrator rights, type the computer number.",
        "rem Contains the panel's enrollment token: do not leave it on student PCs.",
        "setlocal",
        "net session >nul 2>&1",
        "if errorlevel 1 goto elevate",
        "title Classroom Panel setup",
        "echo.",
        "echo   Classroom Panel: connect this computer",
        "echo   Takes 5-15 minutes. Do not close this window.",
        "echo.",
        ":ask",
        'set "NUM="',
        'set /p "NUM=  Computer number (for example 7), then Enter: "',
        'echo(%NUM%| findstr /r "^[0-9][0-9]*$" >nul || goto ask',
        "echo.",
        'powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "%s"' % ps,
        "if errorlevel 1 goto failed",
        "echo.",
        "echo   Done. Press any key to restart the computer.",
        "pause >nul",
        "shutdown.exe /r /t 3",
        "rem Downloaded copy (system drive) deletes itself; a copy on a USB stick stays for the next PC.",
        'if /i "%~d0"=="%SystemDrive%" (goto) 2>nul & del "%~f0"',
        "exit /b 0",
        ":failed",
        "echo.",
        "echo   Setup did not finish. Read the messages above, then run this file again.",
        "pause",
        "exit /b 1",
        ":elevate",
        "powershell.exe -NoProfile -Command \"Start-Process -FilePath '%~f0' -Verb RunAs\"",
        "exit /b",
    ]
    return "\r\n".join(lines) + "\r\n"


# ---------------------------------------------------------------- http

class Handler(BaseHTTPRequestHandler):
    server_version = "labctl"

    def log_message(self, fmt, *args):
        # Only what the PCs ask for (agent, programs, registration): shows which PCs are alive.
        path = urllib.parse.urlsplit(self.path).path
        if path.startswith(("/agent/", "/apps", "/api/register", "/bootstrap.ps1", "/setup", "/repair")):
            print("%s %s %s %s" % (time.strftime("%H:%M:%S"), self.client_address[0], self.command, path), flush=True)

    # -- helpers
    def send_json(self, obj, code=200, headers=None):
        data = json.dumps(obj, ensure_ascii=False).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        for k, v in (headers or {}).items():
            self.send_header(k, v)
        self.end_headers()
        self.wfile.write(data)

    def send_bytes(self, data, ctype, code=200):
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(data)

    def body(self):
        n = int(self.headers.get("Content-Length") or 0)
        if not 0 <= n <= 1_000_000:
            raise ValueError("bad size")
        obj = json.loads(self.rfile.read(n) or b"{}")
        if not isinstance(obj, dict):
            raise ValueError("not an object")
        return obj

    def query(self):
        return urllib.parse.parse_qs(urllib.parse.urlsplit(self.path).query)

    def token_ok(self):
        t = self.query().get("t", [""])[0]
        return hmac.compare_digest(t, config["token"])

    def authed(self):
        for part in (self.headers.get("Cookie") or "").split(";"):
            k, _, v = part.strip().partition("=")
            if k == "labsess" and v in sessions:
                return True
        return False

    def send_file(self, path, ctype):
        size = os.path.getsize(path)
        # "Range: bytes=N-" lets a PC resume a big download after the classroom Wi-Fi drops it.
        start = 0
        m = re.match(r"^bytes=(\d+)-$", (self.headers.get("Range") or "").strip())
        if m and 0 < int(m.group(1)) < size:
            start = int(m.group(1))
            self.send_response(206)
            self.send_header("Content-Range", "bytes %d-%d/%d" % (start, size - 1, size))
        else:
            self.send_response(200)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(size - start))
        self.send_header("Accept-Ranges", "bytes")
        self.end_headers()
        with open(path, "rb") as f:
            f.seek(start)
            while True:
                chunk = f.read(1 << 20)
                if not chunk:
                    break
                self.wfile.write(chunk)

    # -- GET
    def do_GET(self):
        global setup_open_until
        path = urllib.parse.urlsplit(self.path).path
        if path in ("/", "/index.html"):
            return self.send_file(os.path.join(WEB, "index.html"), STATIC_TYPES[".html"])
        if path.startswith("/web/"):
            name = os.path.basename(path)
            full = os.path.join(WEB, name)
            ext = os.path.splitext(name)[1]
            if ext in STATIC_TYPES and os.path.isfile(full):
                return self.send_file(full, STATIC_TYPES[ext])
            return self.send_error(404)

        # PC-facing endpoints (enrollment token)
        if path == "/bootstrap.ps1":
            if not self.token_ok():
                return self.send_error(403)
            host = self.headers.get("Host", "")
            if not re.match(r"^[A-Za-z0-9.\-:\[\]]+$", host):
                return self.send_error(400)
            with open(os.path.join(AGENT, "bootstrap.ps1"), encoding="utf-8") as f:
                script = f.read()
            with open(KEY + ".pub") as f:
                pub = f.read().strip()
            script = (script.replace("__SERVER__", "http://" + host)
                      .replace("__TOKEN__", config["token"]).replace("__PUBKEY__", pub)
                      .replace("__BUILD__", agent_build()))
            return self.send_bytes(script.encode(), "text/plain; charset=utf-8")
        if path in ("/setup", "/setup.cmd", "/repair", "/repair.cmd"):
            if not (self.token_ok() or time.time() < setup_open_until):
                msg = "The installer link is closed. On the Mac, open Classroom Panel > Setup, then try again.\n"
                return self.send_bytes(msg.encode(), "text/plain; charset=utf-8", 403)
            repair = path.startswith("/repair")
            data = setup_cmd(self.headers.get("Host", ""), repair).encode("ascii")
            self.send_response(200)
            self.send_header("Content-Type", "application/octet-stream")
            self.send_header("Content-Disposition", 'attachment; filename="%s"'
                             % ("classroom-repair.cmd" if repair else "classroom-setup.cmd"))
            self.send_header("Content-Length", str(len(data)))
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            self.wfile.write(data)
            return
        if path == "/agent/build":
            if not self.token_ok():
                return self.send_error(403)
            return self.send_bytes(agent_build().encode(), "text/plain")
        if path.startswith("/agent/"):
            name = path[len("/agent/"):]
            if not self.token_ok():
                return self.send_error(403)
            if name not in AGENT_FILES:
                return self.send_error(404)
            return self.send_file(os.path.join(AGENT, name), "text/plain; charset=utf-8")
        if path == "/screen/wanted":
            q = self.query()
            name = q.get("name", [""])[0]
            if not screen_key_ok(name, q.get("k", [""])[0]):
                return self.send_error(403)
            now = time.time()
            want = b"2" if now - screen_hd.get(name, 0) < 8 else b"1" if now - screen_wanted.get(name, 0) < 8 else b"0"
            return self.send_bytes(want, "text/plain")
        if path == "/apps.json":
            if not self.token_ok():
                return self.send_error(403)
            with state_lock:
                # Removed programs stay listed so that PCs uninstall them, also PCs that were off.
                out = [{"id": a["id"], "name": a["name"], "removed": True} if a.get("removed") else
                       dict({"id": a["id"], "name": a["name"], "kind": a["kind"], "args": a["args"],
                             "sha256": a["sha256"], "url": "/apps/" + a["id"]},
                            **{k: a[k] for k in ("itch_page", "itch_upload", "web_url") if a.get(k)}) for a in apps]
            return self.send_bytes(json.dumps(out).encode(), "application/json")
        if path.startswith("/share/"):
            if not self.token_ok():
                return self.send_error(403)
            fid = path[len("/share/"):]
            if not re.match(r"^[0-9a-f]{8}$", fid):
                return self.send_error(404)
            folder = os.path.join(SHARE_DIR, fid)
            names = os.listdir(folder) if os.path.isdir(folder) else []
            if not names:
                return self.send_error(404)
            return self.send_file(os.path.join(folder, names[0]), "application/octet-stream")
        if path.startswith("/apps/"):
            if not self.token_ok():
                return self.send_error(403)
            app = next((a for a in apps if a["id"] == path[len("/apps/"):] and not a.get("removed")), None)
            if not app or not os.path.isfile(app_path(app)):
                return self.send_error(404)
            return self.send_file(app_path(app), "application/octet-stream")

        if path.startswith("/guide/"):
            if not self.authed():
                return self.send_error(403)
            lesson = next((l for l in load_lessons() if l["id"] == path[len("/guide/"):]), None)
            try:
                if not lesson:
                    raise ValueError("No such lesson")
                return self.send_bytes(guide_html(lesson).encode(), "text/html; charset=utf-8")
            except ValueError as e:
                return self.send_bytes(str(e).encode(), "text/plain; charset=utf-8", 404)

        if path == "/signin":   # sign-in window on a student PC (screen key)
            q = self.query()
            name = q.get("name", [""])[0]
            if not screen_key_ok(name, q.get("k", [""])[0]):
                return self.send_error(403)
            return self.send_json(JOURNAL.signin_state(name))

        # Teacher-facing API
        if not path.startswith("/api/"):
            return self.send_error(404)
        if not self.authed():
            return self.send_json({"error": "auth"}, 401)
        if path == "/api/journal":
            sid = self.query().get("id", [""])[0]
            out = JOURNAL.summary()
            if sid:
                with JOURNAL.lock:
                    s = JOURNAL.session(sid)
                    out["session"] = JOURNAL.view(s) if s else None
            return self.send_json(out)
        if path == "/api/journal/csv":
            try:
                text = JOURNAL.csv(self.query().get("id", [""])[0])
            except ValueError as e:
                return self.send_json({"error": str(e)}, 404)
            data = text.encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "text/csv; charset=utf-8")
            self.send_header("Content-Disposition", 'attachment; filename="dziennik.csv"')
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)
            return
        if path == "/api/state":
            with state_lock:
                out = []
                for name in sorted(hosts):
                    h = dict(hosts[name])
                    h.update(status.get(name, {}))
                    h.setdefault("online", False)
                    out.append(h)
                running = sum(1 for j in jobs for e in j["hosts"].values() if e["state"] == "running")
            return self.send_json({"hosts": out, "running": running,
                                   "local": self.client_address[0] in ("127.0.0.1", "::1")})
        if path == "/api/apps":
            with state_lock:
                return self.send_json({"apps": [a for a in apps if not a.get("removed")],
                                       "downloads": [{k: d.get(k) for k in ("id", "name", "url", "got", "total", "error")}
                                                     for d in downloads]})
        if path == "/api/snippets":
            return self.send_json({"snippets": load_json(SNIPPETS, DEFAULT_SNIPPETS)})
        if path == "/api/lessons":
            return self.send_json({"lessons": [
                {"id": l["id"], "title": l.get("title", l["id"]), "subtitle": l.get("subtitle", ""),
                 "guide": os.path.isfile(os.path.join(LESSONS, l["id"], "guide.md")),
                 "steps": [{k: st.get(k) for k in ("label", "type", "confirm", "destructive")}
                           for st in l.get("steps", [])]} for l in load_lessons()]})
        if path == "/api/service":
            lesson = next((l for l in load_lessons() if l["id"] == self.query().get("lesson", [""])[0]), None)
            try:
                if not lesson:
                    raise ValueError("No such lesson")
                return self.send_json({"url": service_url(lesson, self.headers.get("Host", ""))})
            except (ValueError, OSError) as e:
                return self.send_json({"error": str(e)})
        if path == "/api/jobs":
            with state_lock:
                out = [{"id": j["id"], "action": j["action"], "args": j["args"], "started": j["started"],
                        "hosts": {n: {"state": e["state"], "log": e["log"][-200:]} for n, e in j["hosts"].items()}}
                       for j in reversed(jobs)]
            return self.send_json({"jobs": out})
        if path == "/api/info":
            setup_open_until = time.time() + SETUP_OPEN_SECONDS
            addrs = lan_addresses()
            cmds = ['& ([scriptblock]::Create((irm -UseBasicParsing "http://%s/bootstrap.ps1?t=%s"))) 01'
                    % (a, config["token"]) for a in addrs]
            return self.send_json({"addresses": addrs, "bootstrap": cmds,
                                   "setup_url": "/setup.cmd?t=" + config["token"],
                                   "setup_links": ["http://%s/setup" % a for a in addrs]})
        if path == "/api/screen":
            name = self.query().get("name", [""])[0]
            host = hosts.get(name)
            if not host:
                return self.send_error(404)
            now = time.time()
            screen_wanted[name] = now          # the PC starts pushing within 2 seconds
            if self.query().get("hd", [""])[0] == "1":
                screen_hd[name] = now          # enlarged: full resolution
            cached = screen_cache.get(name)
            if cached and (now - cached[0] < SCREEN_FRESH or now - ssh_shot_at.get(name, 0) < 15):
                return self.send_bytes(cached[1], cached[2])
            if now - ssh_shot_at.get(name, 0) < 15:
                return self.send_json({"error": "Waiting for the screen"}, 409)
            # No live picture (old agent, or the PC just started): one screenshot over SSH,
            # at most every 15 seconds per PC.
            ssh_shot_at[name] = now
            rc, out, err = ssh_run(host, LABCTL + "screenshot", timeout=40)
            if rc != 0:
                return self.send_json({"error": (err or "No session").strip()[-200:]}, 409)
            try:
                img = base64.b64decode(out.strip())
            except ValueError:
                return self.send_json({"error": "bad image"}, 502)
            screen_cache[name] = (now, img, "image/png")
            return self.send_bytes(img, "image/png")
        return self.send_error(404)

    # -- POST
    def do_POST(self):
        path = urllib.parse.urlsplit(self.path).path
        if path == "/screen/push":
            q = self.query()
            name = q.get("name", [""])[0]
            if not screen_key_ok(name, q.get("k", [""])[0]):
                return self.send_error(403)
            n = int(self.headers.get("Content-Length") or 0)
            if not 0 < n <= 3 << 20:
                return self.send_error(400)
            data = self.rfile.read(n)
            if data[:2] != b"\xff\xd8":
                return self.send_error(400)
            screen_cache[name] = (time.time(), data, "image/jpeg")
            return self.send_bytes(b"ok", "text/plain")
        if path == "/signin":
            q = self.query()
            name = q.get("name", [""])[0]
            if not screen_key_ok(name, q.get("k", [""])[0]):
                return self.send_error(403)
            try:
                return self.send_json(JOURNAL.signin(name, str(self.body().get("text", ""))))
            except ValueError:
                return self.send_error(400)
        if path == "/api/heartbeat":
            q = self.query()
            name = q.get("name", [""])[0]
            if not screen_key_ok(name, q.get("k", [""])[0]):
                return self.send_error(403)
            try:
                return self.send_json(heartbeat(name, self.body(), self.client_address[0]))
            except ValueError:
                return self.send_error(400)
        if path == "/api/register":
            try:
                ok, msg = register(self.body())
            except ValueError:
                ok, msg = False, "bad json"
            return self.send_json({"ok": ok, "msg": msg}, 200 if ok else 403)
        if path == "/api/login":
            try:
                pw = str(self.body().get("password", ""))
            except ValueError:
                pw = ""
            if hmac.compare_digest(hash_password(pw, config["salt"]), config["password_hash"]):
                sid = secrets.token_urlsafe(24)
                sessions.add(sid)
                return self.send_json({"ok": True}, headers={
                    "Set-Cookie": "labsess=%s; HttpOnly; SameSite=Strict; Path=/; Max-Age=2592000" % sid})
            time.sleep(1)
            return self.send_json({"ok": False}, 403)

        if not self.authed():
            return self.send_json({"error": "auth"}, 401)
        if path == "/api/share/upload":
            filename = os.path.basename(self.query().get("name", [""])[0]).strip()
            filename = re.sub(r'[\\/:*?"<>|\x00-\x1f]', "_", filename)[:120].strip(". ") or "file"
            n = int(self.headers.get("Content-Length") or 0)
            if n <= 0 or n > 4 << 30:
                return self.send_json({"error": "Bad file size"}, 400)
            # Files older than a week are gone by now: every PC that was on has its copy.
            for old in os.listdir(SHARE_DIR):
                od = os.path.join(SHARE_DIR, old)
                if os.path.isdir(od) and time.time() - os.path.getmtime(od) > 7 * 86400:
                    shutil.rmtree(od, ignore_errors=True)
            fid = secrets.token_hex(4)
            folder = os.path.join(SHARE_DIR, fid)
            os.makedirs(folder)
            left = n
            with open(os.path.join(folder, filename), "wb") as f:
                while left:
                    chunk = self.rfile.read(min(left, 1 << 20))
                    if not chunk:
                        break
                    f.write(chunk)
                    left -= len(chunk)
            if left:
                shutil.rmtree(folder, ignore_errors=True)
                return self.send_json({"error": "Upload interrupted"}, 400)
            return self.send_json({"ok": True, "src": "/share/" + fid, "name": filename})
        if path == "/api/apps/upload":
            filename = os.path.basename(self.query().get("name", [""])[0])
            stem, ext = os.path.splitext(filename)
            kind = APP_KINDS.get(ext.lower())
            if not kind:
                return self.send_json({"error": "Choose an MSI, EXE, or ZIP file"}, 400)
            n = int(self.headers.get("Content-Length") or 0)
            if n <= 0 or n > 4 << 30:
                return self.send_json({"error": "Bad file size"}, 400)
            app = {"id": secrets.token_hex(4), "name": stem.strip()[:80] or "Program", "kind": kind,
                   "size": n, "added": time.time()}
            tmp = app_path(app) + ".part"
            digest = hashlib.sha256()
            with open(tmp, "wb") as f:
                left = n
                while left:
                    chunk = self.rfile.read(min(left, 1 << 20))
                    if not chunk:
                        break
                    f.write(chunk)
                    digest.update(chunk)
                    left -= len(chunk)
            if left:
                os.remove(tmp)
                return self.send_json({"error": "Upload interrupted"}, 400)
            with open(tmp, "rb") as f:
                magic = f.read(8)
            expected = {"zip": b"PK", "exe": b"MZ", "msi": b"\xd0\xcf\x11\xe0"}[kind]
            if not magic.startswith(expected):
                os.remove(tmp)
                return self.send_json({"error": "The file is not a real %s file" % kind.upper()}, 400)
            os.replace(tmp, app_path(app))
            app["sha256"] = digest.hexdigest()
            app["args"] = detect_silent_args(app_path(app), kind)
            with state_lock:
                apps.append(app)
                save_json(APPS, apps)
            # No automatic install: computers get the program when the teacher presses Send.
            return self.send_json({"ok": True, "app": app, "sent": 0})
        try:
            body = self.body()
        except ValueError:
            return self.send_json({"error": "bad json"}, 400)
        if path.startswith("/api/journal/"):
            what = path[len("/api/journal/"):]
            try:
                if what == "start":
                    JOURNAL.start(str(body.get("klasa", "")), str(body.get("lesson", "")))
                elif what == "end":
                    JOURNAL.end()
                elif what == "check":
                    JOURNAL.run_check_now()
                elif what == "class":
                    JOURNAL.set_class(body.get("klasa", ""), body.get("text", ""))
                elif what == "config":
                    JOURNAL.set_config(body)
                elif what == "grade":
                    JOURNAL.override(str(body.get("id", "")), str(body.get("name", "")), body.get("pl"),
                                     body.get("ua"), str(body.get("note", "")))
                elif what == "assign":
                    JOURNAL.assign(str(body.get("id", "")), str(body.get("name", "")), str(body.get("pc", "")))
                elif what == "delete":
                    JOURNAL.delete(str(body.get("id", "")))
                else:
                    return self.send_error(404)
            except (ValueError, TypeError, KeyError) as e:
                return self.send_json({"error": str(e) or "Bad request"}, 400)
            return self.send_json(dict(JOURNAL.summary(), ok=True))
        if path == "/api/apps/add_url":
            url = str(body.get("url", "")).strip()
            if not URL_RE.match(url):
                return self.send_json({"error": "Paste a link that starts with https://"}, 400)
            d = {"id": secrets.token_hex(4), "url": url, "name": str(body.get("name", "")).strip()[:80],
                 "args": str(body.get("args", "")).strip()[:300], "got": 0, "total": 0}
            with state_lock:
                downloads.append(d)
            threading.Thread(target=download_app, args=(d,), daemon=True).start()
            return self.send_json({"ok": True, "id": d["id"]})
        if path == "/api/apps/cancel":
            with state_lock:
                for d in [d for d in downloads if d["id"] == str(body.get("id", ""))]:
                    d["cancel"] = True
                    if d.get("error"):
                        downloads.remove(d)
            return self.send_json({"ok": True})
        if path == "/api/snippets":
            items = body.get("snippets")
            if not isinstance(items, list):
                return self.send_json({"error": "Bad list"}, 400)
            clean = [{"name": str(x.get("name", ""))[:60], "shell": "cmd" if x.get("shell") == "cmd" else "ps",
                      "script": str(x.get("script", ""))[:6000]} for x in items[:200] if isinstance(x, dict)]
            save_json(SNIPPETS, clean)
            return self.send_json({"ok": True, "snippets": clean})
        if path == "/api/terminal":
            # Opens Terminal on this Mac with a PowerShell session on the PC (only from this Mac).
            if self.client_address[0] not in ("127.0.0.1", "::1"):
                return self.send_json({"error": "Open the panel on the Mac itself for this"}, 403)
            host = hosts.get(str(body.get("host", "")))
            if not host or not host.get("ip"):
                return self.send_json({"error": "No such computer"}, 404)
            import shlex
            line = " ".join(shlex.quote(a) for a in ["ssh", "-t", "-i", KEY, "-o", "UserKnownHostsFile=" + KNOWN,
                                                      "-o", "StrictHostKeyChecking=accept-new",
                                                      "labadmin@" + host["ip"], "powershell"])
            line = line.replace("\\", "\\\\").replace('"', '\\"')
            subprocess.Popen(["osascript", "-e", 'tell application "Terminal"', "-e", "activate",
                              "-e", 'do script "%s"' % line, "-e", "end tell"])
            return self.send_json({"ok": True})
        if path in ("/api/apps/update", "/api/apps/remove", "/api/apps/send"):
            with state_lock:
                app = next((a for a in apps if a["id"] == str(body.get("id", "")) and not a.get("removed")), None)
            if path != "/api/apps/send" and not app:
                return self.send_json({"error": "No such program"}, 404)
            if path == "/api/apps/update":
                with state_lock:
                    if "args" in body:
                        app["args"] = str(body["args"]).strip()[:300]
                    if str(body.get("name", "")).strip():
                        app["name"] = str(body["name"]).strip()[:80]
                    save_json(APPS, apps)
                return self.send_json({"ok": True, "app": app})
            if path == "/api/apps/remove":
                # Keep a tombstone: every PC uninstalls the program silently, now or when it starts.
                with state_lock:
                    for k in ("args", "sha256", "size"):
                        app.pop(k, None)
                    app.update(removed=True, removed_at=time.time())
                    save_json(APPS, apps)
                try:
                    os.remove(app_path(app))
                except OSError:
                    pass
                names = online_hosts()
                if names:
                    start_job("apps_sync", names, {"program": app["name"], "remove": True})
                return self.send_json({"ok": True, "sent": len(names)})
            names = online_hosts()
            if not names:
                return self.send_json({"error": "None of the computers are online"}, 409)
            start_job("apps_sync", names, {"program": app["name"], "id": app["id"]} if app else {"program": "all"})
            return self.send_json({"ok": True, "sent": len(names)})
        names = [n for n in body.get("hosts", []) if n in hosts]
        if path == "/api/action":
            if not names:
                return self.send_json({"error": "No computers selected"}, 400)
            args = body.get("args") or {}
            try:
                job = start_job(str(body.get("action")), names, args)
            except ValueError as e:
                return self.send_json({"error": str(e)}, 400)
            return self.send_json({"ok": True, "job": job["id"]})
        if path == "/api/layout":
            try:
                cols = int(body.get("cols", layout["cols"]))
                aisle = int(body.get("aisle", layout["aisle"]))
                seats = {str(k): int(v) for k, v in (body.get("seats") or layout["seats"]).items()}
            except (TypeError, ValueError, AttributeError):
                return self.send_json({"error": "Bad layout"}, 400)
            if not (2 <= cols <= 12 and 0 <= aisle < cols and all(0 <= v < 400 for v in seats.values())):
                return self.send_json({"error": "Bad layout"}, 400)
            with state_lock:
                layout.update(cols=cols, aisle=aisle, seats=seats)
                save_json(LAYOUT, layout)
            return self.send_json({"ok": True, "layout": layout})
        if path == "/api/wol":
            return self.send_json({"ok": True, "sent": wake(names)})
        if path == "/api/hosts/remove":
            with state_lock:
                for n in names:
                    hosts.pop(n, None)
                    status.pop(n, None)
                save_json(HOSTS, hosts)
            return self.send_json({"ok": True})
        if path == "/api/logout":
            for part in (self.headers.get("Cookie") or "").split(";"):
                k, _, v = part.strip().partition("=")
                if k == "labsess":
                    sessions.discard(v)
            return self.send_json({"ok": True})
        return self.send_error(404)


def host_info(name):
    with state_lock:
        st = status.get(name, {})
        return {"online": bool(st.get("online")), "user": st.get("user", "")}


def journal_check(names, lesson, step, sid):
    st = lesson["steps"][step]
    start_job("lesson", names, {"lesson": lesson["id"], "step": step, "title": lesson.get("title", ""),
                                "label": st.get("label", "Check"), "session": sid, "journal": True})


def main():
    setup()
    atexit.register(stop_services)
    # Quitting the Mac app sends SIGTERM: exit normally so the lesson helpers stop too.
    signal.signal(signal.SIGTERM, lambda *a: sys.exit(0))
    threading.Thread(target=poller, daemon=True).start()
    # The default queue holds only 5 waiting connections. 20 PCs send heartbeats and screen
    # pictures all the time: the queue overflowed and downloads failed with "Unable to
    # connect to the remote server". 128 is the macOS limit (kern.ipc.somaxconn).
    ThreadingHTTPServer.request_queue_size = 128
    srv = ThreadingHTTPServer(("0.0.0.0", PORT), Handler)
    srv.daemon_threads = True
    print("Panel: http://localhost:%d" % PORT)
    for a in lan_addresses():
        print("  on the network: http://%s" % a)
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        print()
        sys.exit(0)


if __name__ == "__main__":
    main()
