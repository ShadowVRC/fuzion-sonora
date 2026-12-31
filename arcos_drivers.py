#!/usr/bin/env python3
"""Which hardware this computer has, and which extra driver packages it can use."""
import re
import subprocess

FIRMWARE = ["linux-firmware", "sof-firmware", "alsa-firmware", "alsa-ucm-conf"]
NVIDIA = ["nvidia-open", "nvidia-utils", "lib32-nvidia-utils", "nvidia-prime"]
BROADCOM = ["linux-headers", "broadcom-wl-dkms"]
KINDS = {"0300": "Graphics", "0302": "Graphics", "0380": "Graphics", "0401": "Sound", "0403": "Sound",
         "0200": "Network", "0280": "Wi-Fi"}


def parse(text):
    """Devices from `lspci -nn` output."""
    found = []
    for line in text.splitlines():
        m = re.match(r"\S+ .*?\[([0-9a-f]{4})\]: (.*) \[([0-9a-f]{4}):([0-9a-f]{4})\]", line)
        if m and m.group(1) in KINDS:
            found.append({"kind": KINDS[m.group(1)], "name": m.group(2), "vendor": m.group(3), "device": m.group(4)})
    return found


def installed(packages):
    return all(subprocess.run(["pacman", "-Q", p], capture_output=True).returncode == 0 for p in packages)


def advice(dev, is_installed=installed):
    """(status text, packages to offer or [])."""
    if dev["vendor"] == "10de" and dev["kind"] == "Graphics":
        if int(dev["device"], 16) < 0x1e00:   # older than the RTX 20 / GTX 16 series
            return "Uses the basic open driver. NVIDIA's current driver does not support this older card.", []
        ready = is_installed(NVIDIA)
        return ("NVIDIA driver installed." if ready else "NVIDIA's driver is available for games."), NVIDIA
    if dev["vendor"] == "14e4" and dev["kind"] == "Wi-Fi":
        ready = is_installed(BROADCOM)
        return ("Broadcom driver installed." if ready else "Install if Wi-Fi does not work."), BROADCOM
    if dev["kind"] == "Sound":
        return ("Ready." if is_installed(FIRMWARE) else "Sound firmware is missing."), FIRMWARE
    return "Ready. The driver is built in.", []


def devices():
    try:
        out = subprocess.run(["lspci", "-nn"], capture_output=True, text=True, timeout=10).stdout
    except (OSError, subprocess.TimeoutExpired):
        return []
    return parse(out)
