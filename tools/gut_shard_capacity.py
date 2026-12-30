"""Admission for one or two GUT processes sharing a box_hold slot."""
import fcntl
import os
from pathlib import Path
import subprocess
import sys

GIB = 1024**3
LIMIT = 6 * GIB
RESERVE = 8 * GIB


def capacity(available, slice_free, engines):
    # Reserve the full budget even for a newly launched, still-small process.
    return max(0, min(2 - engines, (available - RESERVE) // LIMIT, slice_free // LIMIT))


def engines():
    p = subprocess.run(["pgrep", "-c", "-x", "godot"], capture_output=True, text=True)
    if p.returncode not in (0, 1):
        raise RuntimeError(p.stderr)
    return int(p.stdout)


def capacity_now():
    available = next(int(line.split()[1]) * 1024 for line in
                     Path("/proc/meminfo").read_text().splitlines() if line.startswith("MemAvailable:"))
    group = subprocess.check_output(["systemctl", "--user", "show", "devjobs.slice",
                                     "-p", "ControlGroup", "--value"], text=True).strip()
    if not group.endswith("/devjobs.slice"):
        raise RuntimeError("devjobs.slice unavailable")
    base = Path("/sys/fs/cgroup") / group.lstrip("/")
    free = int((base / "memory.max").read_text()) - int((base / "memory.current").read_text())
    return capacity(available, free, engines())


def launch(argv):
    if argv[1:4] != ["--headless", "--audio-driver", "Dummy"]:
        sys.exit("Expected a headless Dummy engine")
    if "addons/gut/gut_cmdln.gd" in argv:
        argv.append("-gjunit_xml_file=" + os.environ["SHARD_JUNIT"])
    # The runner already holds the seat. Serialize the final check through exec,
    # including when both devjobs finish setup at the same instant. Python opens
    # this fd close-on-exec. The second process then sees the first in pgrep.
    with open(os.environ["SHARD_LOCK"], "a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        subprocess.run(["tools/box_busy.sh"], check=True, stdout=sys.stderr)
        if not capacity_now():
            sys.exit("No capacity for another engine")
        os.execv(argv[0], argv)


if __name__ == "__main__":
    if len(sys.argv) == 1:
        print(capacity_now())
    else:
        launch(sys.argv[1:])
