#!/usr/bin/env python3
"""Per-app memory, CPU and GPU usage, as one JSON line per sample.

Processes are grouped by the systemd app scope they were launched in, so every
helper process counts towards its app. Runs until stdout closes.

mem: KiB of RAM (PSS, so shared libraries are split fairly) plus GPU buffers
cpu: share of all cores, 0-1
swap: KiB swapped out (SwapPss)
pids: every process of the app. roots: the ones whose parent belongs to another app
gpu: share of the busiest GPU engine, 0-1. The top-level one is the whole GPU, if known
"""
import glob
import json
import os
import re
import sys
import time

INTERVAL = 2.0
TICKS = os.sysconf("SC_CLK_TCK")
CORES = os.cpu_count() or 1
PAGE_KIB = os.sysconf("SC_PAGE_SIZE") // 1024
# Launchers that say nothing about which app this is
WRAPPERS = {"bash", "sh", "fish", "zsh", "dash", "env", "systemd", "(sd-pam)", "python3", "python", "bwrap",
            "userpages", "uwsm", "sudo", "login", "sddm-helper", "start-hyprland", "gamemoderun"}
SCOPE = re.compile(r"^app-(?:flatpak-)?(.+?)(?:-\d+|@[^.]*)?\.(?:scope|service|slice)$")

# Units systemd-run made a name up for, like run-p3238-i33005.service
TRANSIENT = re.compile(r"^run-(?:p\d+-i\d+|[ru]?[0-9a-f]+)\.")


def read(path):
    with open(path, errors="replace") as file:
        return file.read()


def unescape(name):
    return re.sub(r"\\x([0-9a-f]{2})", lambda match: chr(int(match[1], 16)), name)


def process(pid):
    stat = read(f"/proc/{pid}/stat")
    comm = stat[stat.index("(") + 1:stat.rindex(")")]
    fields = stat[stat.rindex(")") + 2:].split()
    return {"comm": comm, "ppid": fields[1], "ticks": int(fields[11]) + int(fields[12]), "start": fields[19],
            "cgroup": read(f"/proc/{pid}/cgroup").strip().rpartition("::")[2]}


def memory(pid):
    """(RAM, swap) in KiB."""
    try:
        rollup = read(f"/proc/{pid}/smaps_rollup")
        swap = re.search(r"^SwapPss:\s+(\d+)", rollup, re.M)
        return int(re.search(r"^Pss:\s+(\d+)", rollup, re.M)[1]), int(swap[1]) if swap else 0
    except (OSError, TypeError):
        # Another user's process: private pages are the closest readable figure
        try:
            _, resident, shared = read(f"/proc/{pid}/statm").split()[:3]
            ram = (int(resident) - int(shared)) * PAGE_KIB
        except (OSError, ValueError):
            return 0, 0
        try:
            swap = re.search(r"^VmSwap:\s+(\d+)", read(f"/proc/{pid}/status"), re.M)
            return ram, int(swap[1]) if swap else 0
        except OSError:
            return ram, 0


def swap_totals():
    """(used, total) swap in KiB."""
    try:
        info = dict(re.findall(r"^(\w+):\s+(\d+)", read("/proc/meminfo"), re.M))
        total = int(info.get("SwapTotal", 0))
        return total - int(info.get("SwapFree", 0)), total
    except OSError:
        return 0, 0


def gpu_clients(pid):
    """Engine time and buffer size per DRM client. One client can be open on several fds."""
    try:
        fds = os.listdir(f"/proc/{pid}/fd")
    except OSError:
        return
    for fd in fds:
        try:
            if not os.readlink(f"/proc/{pid}/fd/{fd}").startswith("/dev/dri/"):
                continue
            info = dict(re.findall(r"^(drm-[\w-]+):\s+(.*)$", read(f"/proc/{pid}/fdinfo/{fd}"), re.M))
        except OSError:
            continue
        if "drm-client-id" not in info:
            continue
        engines = {key: int(value.split()[0]) for key, value in info.items()
                   if key.startswith("drm-engine-") and value.endswith(" ns")}
        size = 0
        for key, sign in (("drm-resident-", 1), ("drm-shared-", -1)):
            for name, value in info.items():
                if name.startswith(key):
                    amount, _, unit = value.partition(" ")
                    size += sign * int(amount) * {"KiB": 1, "MiB": 1024}.get(unit, 1 / 1024)
        yield (info.get("drm-driver"), info.get("drm-pdev"), info["drm-client-id"]), engines, max(size, 0)


def gpu_busy():
    """Nanoseconds the whole GPU has been busy, or None where the driver does not say (only Apple's does)."""
    for path in glob.glob("/sys/class/drm/card*/device/agx_stats"):
        try:
            return int(re.search(r"^busy_ns\s+(\d+)", read(path), re.M)[1])
        except (OSError, TypeError):
            pass
    return None


def app_of(pid, processes):
    """(group, name to look up, whether it is a background service) for a process."""
    cgroup = processes[pid]["cgroup"]
    if not cgroup.startswith("/user.slice"):
        return "system", "system", False
    for part in cgroup.split("/"):
        match = SCOPE.match(part)
        if match:
            name = unescape(match[1])
            return name.rpartition(".")[2].lower() or name, name, False
    unit = cgroup.rpartition("/")[2]
    service = unit.endswith(".service") and not unit.startswith("user@")
    if service and not TRANSIENT.match(unit):
        name = unescape(unit.removesuffix(".service"))
        return name.lower(), name, True
    # Started straight from the session or by systemd-run: the outermost process that is not a launcher
    name, current = processes[pid]["comm"], pid
    while current in processes and processes[current]["comm"] != "Hyprland":
        if processes[current]["cgroup"] == cgroup and processes[current]["comm"] not in WRAPPERS:
            name = processes[current]["comm"]
        current = processes[current]["ppid"]
    return name.lower(), name, service


def fold_services(apps):
    """Merge background services that use next to nothing into one entry."""
    kept, rest = {}, {"id": "background", "name": "background", "mem": 0, "swap": 0, "cpu": 0, "gpu": 0, "procs": 0}
    for group, app in apps.items():
        if app.pop("service") and app["mem"] < 50 * 1024 and app["swap"] < 50 * 1024 and app["cpu"] < 0.02 and app["gpu"] < 0.02:
            for key in ("mem", "swap", "cpu", "gpu", "procs"):
                rest[key] += app[key]
        else:
            kept[group] = app
    if rest["procs"]:
        kept["background"] = rest
    return kept


def main():
    last_ticks, last_engines, last_time, last_busy = {}, {}, None, None
    while True:
        processes, apps, ticks, engines, seen, groups = {}, {}, {}, {}, set(), {}
        now = time.monotonic()
        busy = gpu_busy()
        elapsed = now - last_time if last_time else None
        for pid in filter(str.isdigit, os.listdir("/proc")):
            try:
                processes[pid] = process(pid)
            except (OSError, ValueError, IndexError):
                continue  # Exited while being read
        for pid, info in processes.items():
            if info["ppid"] == "2" or pid == "2":
                continue  # Kernel threads
            group, name, service = app_of(pid, processes)
            app = apps.setdefault(group, {"id": group, "name": name, "mem": 0, "swap": 0, "cpu": 0, "procs": 0, "gpu": {}, "service": service,
                                              "pids": [], "roots": []})
            groups[pid] = group
            app["procs"] += 1
            app["pids"].append(int(pid))
            ram, swap = memory(pid)
            app["mem"] += ram
            app["swap"] += swap
            key = (pid, info["start"])
            ticks[key] = info["ticks"]
            if elapsed:
                app["cpu"] += max(0, info["ticks"] - last_ticks.get(key, info["ticks"])) / TICKS / elapsed / CORES
            for client, used, size in gpu_clients(pid):
                if client in seen:
                    continue
                seen.add(client)
                app["mem"] += size
                engines[client] = used
                if elapsed and client in last_engines:
                    for engine, value in used.items():
                        delta = max(0, value - last_engines[client].get(engine, value)) / 1e9 / elapsed
                        app["gpu"][engine] = app["gpu"].get(engine, 0) + delta
        for pid, group in groups.items():
            if groups.get(processes[pid]["ppid"]) != group:
                apps[group]["roots"].append(int(pid))
        for app in apps.values():
            app["gpu"] = max(app["gpu"].values(), default=0)
        total, scale = None, 1
        if elapsed and busy is not None and last_busy is not None:
            # Jobs of different apps overlap, so their times add up to more than the GPU
            # was really busy. Split the real figure between them instead.
            total = min(1, max(0, busy - last_busy) / 1e9 / elapsed)
            scale = min(1, total / (sum(app["gpu"] for app in apps.values()) or 1))
        for app in apps.values():
            app["gpu"] = round(min(1, app["gpu"] * scale), 4)
            app["cpu"] = round(min(1, app["cpu"]), 4)
            app["mem"] = round(app["mem"])
        apps = fold_services(apps)
        swap_used, swap_total = swap_totals()
        print(json.dumps({"ready": elapsed is not None, "gpu": total, "swapUsed": swap_used, "swapTotal": swap_total,
                          "apps": list(apps.values())}), flush=True)
        # The first sample only has memory, so follow it up quickly
        time.sleep(INTERVAL if elapsed else 0.5)
        last_ticks, last_engines, last_time, last_busy = ticks, engines, now, busy


if __name__ == "__main__":
    try:
        main()
    except (BrokenPipeError, KeyboardInterrupt):
        sys.stdout = None
