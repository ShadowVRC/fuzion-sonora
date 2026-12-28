#!/usr/bin/env python3
"""Disk scanning and "keep my other system" partitioning for the ArcOS installer. Run as root.

   arcos_disk.py scan /dev/nvme0n1
   arcos_disk.py prepare --disk D --mode free|replace|shrink --start SECTOR [--size BYTES] --out FILE

Every check runs before the first change. Partitions that are not the chosen one are never written to.
"""
import argparse
import json
import re
import subprocess
import sys

MiB, GiB = 1024 ** 2, 1024 ** 3
MIN_ARCOS = 30 * GiB
ESP_SIZE = 1 * GiB     # ArcOS gets its own boot partition; the Windows one is left alone
PROTECTED = {
    "C12A7328-F81F-11D2-BA4B-00A0C93EC93B": "Boot (EFI) partition",
    "E3C9E316-0B5C-4DB8-817D-F92DF00215AE": "Windows reserved partition",
    "DE94BBA4-06D1-4D40-A16A-BFD50179D6AC": "Windows recovery partition",
    "21686148-6449-6E6F-744E-656564454649": "BIOS boot partition",
}


class DiskError(Exception):
    pass


def run(*cmd, stdin=None, check=True):
    p = subprocess.run(cmd, capture_output=True, text=True, input=stdin)
    if check and p.returncode:
        raise DiskError("%s failed: %s" % (cmd[0], (p.stderr or p.stdout).strip()[-300:]))
    return p.returncode, p.stdout + p.stderr


def table(disk):
    rc, out = run("sfdisk", "-J", disk, check=False)
    if rc:
        return None
    return json.loads(out[out.index("{"):out.rindex("}") + 1])["partitiontable"]


def probe(dev):
    """(filesystem, label) of a partition."""
    out = run("blkid", "-p", "-o", "export", dev, check=False)[1]
    d = dict(x.split("=", 1) for x in out.splitlines() if "=" in x)
    return d.get("TYPE", ""), d.get("LABEL", "")


def shrink_limit(dev, fs):
    """(smallest safe size in bytes, "") or (None, why it cannot be shrunk)."""
    if fs == "ntfs":
        rc, out = run("ntfsresize", "--info", "--no-progress-bar", dev, check=False)
        m = re.search(r"You might resize at (\d+) bytes", out)
        if rc or not m:
            return None, "Windows did not shut this drive down cleanly. Turn off Fast Startup, restart Windows, then shut down."
        used = int(m.group(1))
    elif fs == "ext4":
        head = run("dumpe2fs", "-h", dev, check=False)[1]
        rc, out = run("resize2fs", "-P", "-f", dev, check=False)
        blocks = re.search(r"minimum size of the filesystem:\s*(\d+)", out)
        size = re.search(r"Block size:\s*(\d+)", head)
        if rc or not blocks or not size:
            return None, "This Linux partition needs a disk check before it can be resized."
        used = int(blocks.group(1)) * int(size.group(1))
    else:
        return None, "Only Windows (NTFS) and Linux (ext4) partitions can be resized."
    return max(int(used * 1.1), used + 2 * GiB), ""


def part_path(disk, num):
    return "%s%s%d" % (disk, "p" if disk[-1].isdigit() else "", num)


def scan(disk):
    t = table(disk)
    if not t or t.get("label") != "gpt":
        return {"disk": disk, "table": t.get("label") if t else None, "segments": []}
    ss = t.get("sectorsize", 512)
    align = MiB // ss
    parts = sorted(t.get("partitions", []), key=lambda p: p["start"])
    segments, cursor = [], t["firstlba"]

    def gap(end):
        start = (cursor + align - 1) // align * align
        stop = (end + 1) // align * align
        if (stop - start) * ss >= GiB:
            segments.append({"kind": "free", "start": start, "bytes": (stop - start) * ss,
                             "label": "Free space", "fs": "", "protected": "", "min_bytes": None, "why": ""})

    for p in parts:
        gap(p["start"] - 1)
        num = int(re.search(r"(\d+)$", p["node"]).group(1))
        fs, label = probe(p["node"])
        protected = PROTECTED.get(p.get("type", "").upper(), "")
        low, why = (None, protected) if protected else shrink_limit(p["node"], fs)
        if fs == "BitLocker":
            why = "Encrypted with BitLocker. Turn BitLocker off in Windows before resizing."
        segments.append({"kind": "part", "num": num, "path": p["node"], "start": p["start"],
                         "bytes": p["size"] * ss, "fs": fs, "label": protected or label or p.get("name", ""),
                         "protected": protected, "min_bytes": low, "why": why})
        cursor = p["start"] + p["size"]
    gap(t["lastlba"])
    return {"disk": disk, "table": "gpt", "sector": ss, "segments": segments}


def plan(disk, mode, start, size):
    """Check the request and return (segment, first sector of ArcOS space, its length in bytes)."""
    info = scan(disk)
    if info["table"] != "gpt":
        raise DiskError("Keeping another system needs a GPT disk. This one can only be erased.")
    ss = info["sector"]
    seg = next((s for s in info["segments"] if s["start"] == start), None)
    if seg is None:
        raise DiskError("The disk changed since it was scanned. Press Refresh and choose again.")
    need = MIN_ARCOS + ESP_SIZE
    if mode == "free":
        if seg["kind"] != "free":
            raise DiskError("That space is not empty.")
        first, room = seg["start"], seg["bytes"]
        length = min(size or room, room)
    elif mode == "replace":
        if seg["kind"] != "part" or seg["protected"]:
            raise DiskError("That partition cannot be replaced.")
        first, length = seg["start"], seg["bytes"] // MiB * MiB
    elif mode == "shrink":
        if seg["kind"] != "part" or seg["min_bytes"] is None:
            raise DiskError(seg["why"] or "That partition cannot be resized.")
        length = size // MiB * MiB
        align = MiB // ss
        end = (seg["start"] + seg["bytes"] // ss) // align * align
        first = end - length // ss
        if (first - seg["start"]) * ss < seg["min_bytes"]:
            raise DiskError("Not enough free room inside that partition for this size.")
    else:
        raise DiskError("Unknown mode.")
    if length < need:
        raise DiskError("ArcOS needs at least %d GB." % (need // GiB))
    return seg, first, length


def shrink(disk, seg, new_first, ss):
    """Make the filesystem smaller first, then the partition around it."""
    dev, new_bytes = seg["path"], (new_first - seg["start"]) * ss
    if seg["fs"] == "ntfs":
        fs_bytes = str(new_bytes - MiB)
        run("ntfsresize", "--no-action", "--no-progress-bar", "--size", fs_bytes, dev, stdin="y\n")
        run("ntfsresize", "--no-progress-bar", "--size", fs_bytes, dev, stdin="y\n")
    else:
        rc, out = run("e2fsck", "-f", "-p", dev, check=False)
        if rc > 1:
            raise DiskError("The disk check found problems, so nothing was resized: " + out[-200:])
        run("resize2fs", dev, "%dK" % (new_bytes // 1024))
    run("sfdisk", "--no-reread", "--no-tell-kernel", "-N", str(seg["num"]), disk,
        stdin=",%d\n" % (new_bytes // ss))


def reread(disk):
    run("partprobe", disk, check=False)
    run("udevadm", "settle", check=False)


def prepare(disk, mode, start, size):
    seg, first, length = plan(disk, mode, start, size)
    ss = table(disk).get("sectorsize", 512)
    run("sgdisk", "--backup=/tmp/arcos-partition-table.backup", disk)
    if mode == "shrink":
        shrink(disk, seg, first, ss)
    elif mode == "replace":
        run("wipefs", "-a", seg["path"])
        run("sgdisk", "-d", str(seg["num"]), disk)
    esp_end = first + ESP_SIZE // ss - 1
    end = first + length // ss - 1
    for a, b, kind, name in ((first, esp_end, "ef00", "ArcOS-boot"), (esp_end + 1, end, "8300", "ArcOS")):
        run("sgdisk", "-a", "1", "-n", "0:%d:%d" % (a, b), "-t", "0:%s" % kind, "-c", "0:%s" % name, disk)
        # sgdisk numbers a new partition itself; the type and name are applied to that one
    reread(disk)
    by_start = {p["start"]: p["node"] for p in table(disk)["partitions"]}
    return by_start[first], by_start[esp_end + 1]


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("command", choices=("scan", "prepare"))
    ap.add_argument("disk_pos", nargs="?")
    ap.add_argument("--disk")
    ap.add_argument("--mode")
    ap.add_argument("--start", type=int)
    ap.add_argument("--size", type=int, default=0)
    ap.add_argument("--out")
    a = ap.parse_args(argv)
    try:
        if a.command == "scan":
            print(json.dumps(scan(a.disk_pos)))
        else:
            esp, root = prepare(a.disk, a.mode, a.start, a.size)
            with open(a.out, "w", encoding="utf-8") as f:
                f.write("%s\n%s\n" % (esp, root))
    except DiskError as e:
        print("ERROR: %s" % e)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
