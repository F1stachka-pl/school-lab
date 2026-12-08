#!/usr/bin/env python3
"""Unattended installs for when the teacher leaves with the Mac.

One PC (the seed) copies the panel's programs while the Mac is here, serves them to the
other PCs and shuts down at a fixed time. Every other PC installs what it is missing
(and Roblox Studio with --roblox), reports to ntfy.sh, then shuts itself down.

Run from the school-lab folder, panel running, Mac on the school Wi-Fi:
  python3 tools/rollout/start.py --seed pc-12 --deadline 18:00 --roblox pc-05 pc-19
  python3 tools/rollout/start.py --wait --from pc-12 --roblox pc-05   # seed already running, pc-05 being set up
  python3 tools/rollout/start.py --status pc-12 pc-05 pc-19
Status from home: ntfy app or https://ntfy.sh/<topic> (default topic below).
"""
import argparse, base64, json, os, socket, subprocess, sys, time

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(ROOT, "data")
TOPIC = "lab-lo-fd2e240ac21a15ed"
PORT = 8766
D = "C:\\ProgramData\\labctl"


def hosts():
    with open(os.path.join(DATA, "hosts.json")) as f:
        return json.load(f)


def ssh(ip, ps, stdin=None, timeout=120):
    """Runs PowerShell on a PC as labadmin. Returns (exit code, stdout)."""
    enc = base64.b64encode(ps.encode("utf-16le")).decode()
    cmd = ["ssh", "-i", os.path.join(DATA, "id_ed25519"), "-o", "UserKnownHostsFile=" + os.path.join(DATA, "known_hosts"),
           "-o", "StrictHostKeyChecking=accept-new", "-o", "BatchMode=yes", "-o", "ConnectTimeout=8", "labadmin@" + ip,
           "powershell -NoProfile -NonInteractive -EncodedCommand " + enc]
    try:
        r = subprocess.run(cmd, input=stdin, capture_output=True, text=True, timeout=timeout)
    except subprocess.TimeoutExpired:
        return 124, "timeout"
    return r.returncode, r.stdout.strip()


def upload(ip, local, remote):
    # scp does not work on these PCs (no sftp subsystem): the file goes through stdin.
    with open(local) as f:
        text = f.read()
    code, out = ssh(ip, "$t = [Console]::In.ReadToEnd(); [IO.File]::WriteAllText('%s', $t, [Text.Encoding]::ASCII); 'ok'" % remote, stdin=text)
    if out != "ok":
        sys.exit("upload to %s failed: %s" % (ip, out))


def task(ip, name, script, args):
    ps = f"""
Unregister-ScheduledTask -TaskName '{name}' -Confirm:$false -ErrorAction SilentlyContinue
$a = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument '-NoProfile -ExecutionPolicy Bypass -File {D}\\{script} {args}'
$p = New-ScheduledTaskPrincipal -UserId 'S-1-5-18' -LogonType ServiceAccount -RunLevel Highest
$s = New-ScheduledTaskSettingsSet -ExecutionTimeLimit (New-TimeSpan -Hours 12) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
Register-ScheduledTask -TaskName '{name}' -Action $a -Principal $p -Settings $s -Force | Out-Null
Start-ScheduledTask '{name}'
(Get-ScheduledTask '{name}').State"""
    return ssh(ip, ps)[1]


def online(ip):
    try:
        with socket.create_connection((ip, 22), 4):
            return True
    except OSError:
        return False


def ready(ip):
    # Set up and the student signed in (Roblox Studio installs into the student's session).
    code, out = ssh(ip, "if ((Test-Path '%s\\config.json') -and ((query user 2>$null) -match 'student')) { 'ready' }" % D)
    return out == "ready"


def self_update(name, ip):
    # The job needs the current agent ("sync-apps-run source=..."); the panel updates PCs
    # on its own too, this just does it now.
    code, out = ssh(ip, "& %s\\labctl.cmd self-update *>&1 | Select-Object -Last 2" % D, timeout=600)
    print("  %s agent update: %s" % (name, out.replace("\r", "").replace("\n", " | ")[-160:]))


def status(names):
    h = hosts()
    for n in names:
        ip = h.get(n, {}).get("ip", "")
        if not ip or not online(ip):
            print(n, "| off or not reachable"); continue
        code, out = ssh(ip, "'ok'; foreach ($f in 'seed','job') { $p = '%s\\' + $f + '.status'; if (Test-Path $p) { $f + ': ' + (Get-Content $p) } }" % D)
        if not out.startswith("ok"):
            print(n, "| no SSH answer"); continue
        print(n, "|", out[2:].strip().replace("\r", "").replace("\n", " ; ") or "no job")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("pcs", nargs="*")
    ap.add_argument("--seed", help="PC that serves the programs (needed when the Mac leaves)")
    ap.add_argument("--from", dest="src", help="use a seed that is already running on this PC")
    ap.add_argument("--deadline", default="18:00", help="seed shuts down at this time")
    ap.add_argument("--safety", default="22:00", help="other PCs shut down at this time even if not finished")
    ap.add_argument("--roblox", action="store_true", help="also install Roblox Studio")
    ap.add_argument("--wait", action="store_true", help="wait until the PCs appear (just set up)")
    ap.add_argument("--status", action="store_true")
    ap.add_argument("--topic", default=TOPIC)
    a = ap.parse_args()
    if a.status:
        return status(([a.seed] if a.seed else []) + a.pcs)

    source = "http://%s:%d" % (hosts()[a.src]["ip"], PORT) if a.src else ""
    if a.seed:
        ip = hosts()[a.seed]["ip"]
        if not online(ip):
            sys.exit(a.seed + " is off")
        self_update(a.seed, ip)
        upload(ip, os.path.join(HERE, "seed.ps1"), D + "\\seed.ps1")
        print("  %s seed task: %s" % (a.seed, task(ip, "labctl-seed", "seed.ps1", f"-Deadline {a.deadline} -Port {PORT} -Topic {a.topic}")))
        source = "http://%s:%d" % (ip, PORT)

    todo = list(a.pcs)
    while todo:
        h = hosts()
        for n in list(todo):
            ip = h.get(n, {}).get("ip", "")
            if not ip or not online(ip):
                if not a.wait:
                    print("  %s is off, skipped" % n); todo.remove(n)
                continue
            if not ready(ip):
                continue
            self_update(n, ip)
            upload(ip, os.path.join(HERE, "job.ps1"), D + "\\job.ps1")
            args = f"-Deadline {a.safety} -Topic {a.topic}" + (f" -Source {source}" if source else "") + (" -Roblox" if a.roblox else "")
            print("  %s job task: %s" % (n, task(ip, "labctl-job", "job.ps1", args)))
            todo.remove(n)
        if todo:
            time.sleep(20)


if __name__ == "__main__":
    main()
