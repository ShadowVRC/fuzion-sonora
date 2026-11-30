# Testing ArcOS Sonora in a virtual machine

## Short answer
Yes. A VM running the real ISO is enough to test the window-management work (round 3) and the shell:
Hyprland, ArcShell, the helper and the apps all run for real inside it. It is NOT a substitute for
hardware testing of graphics drivers, touchpad gestures, power, Wi-Fi/Bluetooth, or real multi-monitor setups.
Mocked hyprctl runs (what I did in round 3) prove only my own logic. The checks below run inside a real session.

## Important caveat about Hyprland in VMs
The ArchWiki and the Hyprland wiki both say Hyprland needs 3D acceleration enabled in a VM, and that it can be slow.
Reports differ by hypervisor (VirtualBox is described as working or flaky depending on the graphics controller;
QEMU/KVM with virtio 3D is often recommended on Linux hosts). The ISO's session script already falls back to
software graphics in a VM, but I have not verified every combination. Keep whatever setup you already boot
successfully, and tell me which one that is.

## Recommended setup (VirtualBox 7, since the ISO already includes its guest tools)
- Type Linux, version Arch Linux (64-bit). Enable EFI.
- 4 CPUs, 8 GB RAM (the live session keeps 4 GB of writable space in memory), 128 MB video memory.
- Display: graphics controller VMSVGA, Enable 3D Acceleration ON.
- Pointing device: USB Tablet (keeps the cursor aligned). Network: NAT.
- Boot the ISO, then take a snapshot called "clean boot" so every test run starts from the same state.
- Other hosts: VMware Workstation (free for personal use, enable 3D) is an alternative on Windows or Linux hosts.
  On a Linux host, QEMU/KVM with virt-manager, a virtio video device and 3D acceleration is another.
- Keyboard: the Windows key may be taken by the host, so Super shortcuts (Super+Space, Super+Q, Super+L) may not
  reach the VM. Use the taskbar buttons instead, or tell me and I will add temporary Alt-based test shortcuts.

## Step 1: automated checks against the real session
In the VM, open a terminal (foot) inside the ArcOS desktop and run:

    arcos-wintest

It opens real windows, then drives them with the real helper and checks what Hyprland reports:
minimize/restore x5, maximize/restore x3 with exact geometry preservation, minimizing a maximized window and restoring it,
two maximized windows on one workspace plus a newly opened window, Hyprland's own maximize request being converted by
the daemon, manual move forgetting the state, workspace switching (minimize/restore across workspaces), closing
windows while minimized and maximized. It writes ~/arcos-wintest/report-*.md and screenshots.

To get the folder out of the VM: run `arcos-wintest --serve` in the VM, add a NAT port forward in VirtualBox
(Settings > Network > Advanced > Port Forwarding: host 8000 to guest 8000), then open http://localhost:8000
on your computer and download the files.

## Step 2: manual checklist (a person has to do these)
Write PASS/FAIL and what you saw for each; screenshots or a short screen recording help (wf-recorder is installed).
1. Title-bar buttons on Files, Settings and Terminal: order is Minimise, Maximise, Close on the right?
2. Title-bar Close closes; Maximise maximizes; a second click restores the old size and position; double-click
   on the title bar does the same. Repeat maximise/restore five times.
3. Title-bar Minimise: does anything happen? (Expected to do nothing on Hyprland; I need to know.)
4. Taskbar: click an app icon: opens; click again: minimizes; click again: restores. The running indicator stays
   (dimmed while minimized). With two windows of one app, check which one is minimized and restored.
5. Context menus: right-click the desktop, an empty taskbar area, a running app icon, a pinned app that is not running.
   Each item does what it says; Escape and clicking outside close the menu; Up/Down/Enter work; the menu stays on
   screen near the screen edges; right-click on an icon does not activate it. "Close All Windows" with 2+ windows.
6. Focus and stacking: open three windows, click between them, minimize the top one: does focus go to another
   window? Does a window you click come to the front?
7. Workspaces (Super+1..5 may not reach the VM; use `hyprctl dispatch workspace 2` in a terminal).
8. Snapping and resizing: NOT implemented yet (no snap code exists). Only record how resizing by dragging an edge behaves.

## What a VM can and cannot tell you
Reliable in a VM: window state logic (minimize/maximize/restore/focus/workspaces), the helper and daemon,
ArcShell loading and its QML errors, taskbar and menu behavior, keyboard navigation inside the shell,
app title-bar behavior (GTK, foot), settings pages, installer/Btrfs/LUKS/bootloader flow later (with a virtual UEFI disk).
Only partly reliable: animation smoothness, blur and performance (a virtual GPU is much slower than real hardware),
Super-key shortcuts (host keyboard capture), cursor behavior.
Needs physical hardware: GPU drivers and Vulkan/Windows-game performance (Wine, Steam), fractional scaling and
real multi-monitor/hotplug, touchpad gestures (the four-finger swipe), brightness keys, battery and power profiles,
suspend/resume, Wi-Fi and Bluetooth radios, real refresh rates and frame pacing, NVIDIA behavior, and installing onto a real disk.

## What to send me after a run
The report-*.md from Step 1, ~/.cache/arcos/win.log, ~/.cache/arcos/shell.log, your PASS/FAIL notes from Step 2,
and which hypervisor and settings you used.
