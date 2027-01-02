#!/usr/bin/env python3
"""Builds the "ArcOS Sonora" icon theme (SVG squircle gradient icons matching the
ArcOS Sonora 8x5 reference sheet).

   python3 arcos_icons.py OUTPUT_DIR

Only icons redesigned by ArcOS live in this theme; everything else inherits from Papirus.
Uses plain SVG shapes and gradients so Qt (Plasma/Dolphin) and GTK render them identically.
"""
import json
import math
import os
import shutil
import sys
import zipfile


# ---------------------------------------------------------------- helpers
def squircle(gid, c1, c2, c3=None):
    """Vibrant gradient squircle with soft drop shadow, inner sheen, and crisp edge."""
    if c3:
        stops = (
            f'<stop offset="0" stop-color="{c1}"/>'
            f'<stop offset="0.52" stop-color="{c2}"/>'
            f'<stop offset="1" stop-color="{c3}"/>'
        )
    else:
        stops = (
            f'<stop offset="0" stop-color="{c1}"/>'
            f'<stop offset="1" stop-color="{c2}"/>'
        )
    defs = (
        f'<linearGradient id="{gid}" x1="0.1" y1="0" x2="0.9" y2="1">{stops}</linearGradient>'
        f'<linearGradient id="{gid}-hi" x1="0" y1="0" x2="0" y2="1">'
        f'<stop offset="0" stop-color="#ffffff" stop-opacity="0.34"/>'
        f'<stop offset="0.55" stop-color="#ffffff" stop-opacity="0.06"/>'
        f'<stop offset="1" stop-color="#ffffff" stop-opacity="0"/></linearGradient>'
    )
    body = (
        f'<rect x="8" y="12" width="112" height="112" rx="30" fill="#0d0f1d" opacity="0.22"/>'
        f'<rect x="8" y="8" width="112" height="112" rx="30" fill="url(#{gid})"/>'
        f'<rect x="8" y="8" width="112" height="62" rx="30" fill="url(#{gid}-hi)"/>'
        f'<rect x="8.75" y="8.75" width="110.5" height="110.5" rx="29.25" fill="none" '
        f'stroke="#ffffff" stroke-opacity="0.28" stroke-width="1.5"/>'
    )
    return defs, body


def svg(defs, body):
    return (
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 128 128">'
        f'<defs>{defs}</defs>{body}</svg>\n'
    )


# ---------------------------------------------------------------- brand logo
def logo_arc():
    defs = (
        '<linearGradient id="lg" x1="0" y1="0" x2="1" y2="1">'
        '<stop offset="0" stop-color="#f28a7b"/><stop offset="1" stop-color="#d96f64"/>'
        '</linearGradient>'
    )
    body = (
        '<path d="M18 92 Q64 16 110 92" fill="none" stroke="url(#lg)" stroke-width="12" stroke-linecap="round"/>'
        '<path d="M46 98 Q74 68 106 96" fill="none" stroke="#ffffff" stroke-opacity="0.55" stroke-width="5" stroke-linecap="round"/>'
    )
    return svg(defs, body)


def logo_arc_mono():
    body = (
        '<path d="M18 92 Q64 16 110 92" fill="none" stroke="#ffffff" stroke-width="12" stroke-linecap="round"/>'
        '<path d="M46 98 Q74 68 106 96" fill="none" stroke="#ffffff" stroke-opacity="0.55" stroke-width="5" stroke-linecap="round"/>'
    )
    return svg("", body)


# ---------------------------------------------------------------- Row 1
def icon_files():
    d, b = squircle("fl", "#ff8d72", "#f26457", "#d94343")
    g = (
        '<path d="M26 42 Q26 34 34 34 H52 L60 42 H94 Q102 42 102 50 V88 Q102 96 94 96 H34 Q26 96 26 88 Z" fill="#ffd9cf"/>'
        '<rect x="26" y="48" width="76" height="48" rx="10" fill="#ffffff" fill-opacity="0.92"/>'
        '<rect x="26" y="48" width="76" height="12" rx="6" fill="#ff9e8a" fill-opacity="0.32"/>'
    )
    return svg(d, b + g)


def icon_browser():
    d, b = squircle("br", "#2684ff", "#1c54e8", "#3d2cb8")
    d += (
        '<radialGradient id="br-f" cx="0.38" cy="0.32" r="0.72">'
        '<stop offset="0" stop-color="#ffe169"/><stop offset="0.45" stop-color="#ff8a3d"/>'
        '<stop offset="1" stop-color="#e83f5b"/></radialGradient>'
    )
    g = (
        '<circle cx="64" cy="66" r="32" fill="url(#br-f)"/>'
        '<circle cx="69" cy="61" r="15" fill="#1e40af"/>'
        '<path d="M52 46 Q46 66 64 78 Q78 86 91 72 Q86 92 64 96 Q36 96 34 68 Q33 52 52 46 Z" fill="#ffae42" opacity="0.9"/>'
        '<path d="M58 34 Q42 40 38 58 Q48 46 62 46 Q56 38 58 34 Z" fill="#ffd86b"/>'
    )
    return svg(d, b + g)


def icon_settings():
    d, b = squircle("st", "#4f5468", "#34394a", "#232634")
    pts = []
    for i in range(8):
        a = math.radians(i * 45)
        for da, r in ((-17, 29), (-9, 39), (9, 39), (17, 29)):
            t = a + math.radians(da)
            pts.append((64 + r * math.sin(t), 64 - r * math.cos(t)))
    path = "M" + " L".join(f"{x:.1f} {y:.1f}" for x, y in pts) + " Z"
    hole = "M64 49 a15 15 0 1 0 0.01 0 Z"
    g = (
        f'<path d="{path} {hole}" fill="#eef0f6" fill-rule="evenodd"/>'
        '<circle cx="64" cy="64" r="10" fill="none" stroke="#9aa0b4" stroke-width="3"/>'
    )
    return svg(d, b + g)


def icon_store():
    d, b = squircle("sr", "#ff4da6", "#ff6d78", "#ff9b54")
    g = (
        '<path d="M48 46 V38 A16 16 0 0 1 80 38 V46" fill="none" stroke="#ffffff" stroke-width="6.5" stroke-linecap="round"/>'
        '<path d="M32 48 H96 L92 94 Q91 100 84 100 H44 Q37 100 36 94 Z" fill="#ffffff" fill-opacity="0.92"/>'
        '<path d="M48 64 Q64 78 80 64" fill="none" stroke="#ff5e8c" stroke-width="4.5" stroke-linecap="round" opacity="0.5"/>'
    )
    return svg(d, b + g)


def icon_terminal():
    d, b = squircle("tm", "#343949", "#212530", "#14161e")
    g = (
        '<path d="M34 45 L58 64 L34 83" fill="none" stroke="#ffffff" stroke-width="9" stroke-linecap="round" stroke-linejoin="round"/>'
        '<path d="M68 84 H94" fill="none" stroke="#f28a7b" stroke-width="9" stroke-linecap="round"/>'
    )
    return svg(d, b + g)


def icon_calculator():
    d, b = squircle("ca", "#42485c", "#2b303f", "#1a1d28")
    g = (
        '<path d="M44 36 V54 M35 45 H53" stroke="#ffffff" stroke-width="6" stroke-linecap="round"/>'
        '<path d="M75 45 H93" stroke="#c8cddc" stroke-width="6" stroke-linecap="round"/>'
        '<path d="M35 76 L53 92 M53 76 L35 92" stroke="#c8cddc" stroke-width="6" stroke-linecap="round"/>'
        '<rect x="70" y="70" width="28" height="28" rx="8" fill="#5bd65b"/>'
        '<path d="M77 80 H91 M77 88 H91" stroke="#ffffff" stroke-width="4.5" stroke-linecap="round"/>'
    )
    return svg(d, b + g)


def icon_gallery():
    d, b = squircle("gl", "#ff4fd8", "#b33bf0", "#6928c9")
    petals = []
    for i in range(6):
        a = i * 60
        petals.append(
            f'<ellipse cx="64" cy="40" rx="11" ry="20" fill="#ffffff" fill-opacity="0.92" transform="rotate({a} 64 64)"/>'
        )
    g = "".join(petals) + '<circle cx="64" cy="64" r="10" fill="#ff7ce5"/>'
    return svg(d, b + g)


def icon_music():
    d, b = squircle("mu", "#4f8cff", "#3d5afe", "#3730a3")
    g = (
        '<path d="M52 84 V40 L90 32 V76" fill="none" stroke="#ffffff" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>'
        '<path d="M52 48 L90 40" stroke="#ffffff" stroke-width="6" stroke-linecap="round"/>'
        '<circle cx="42" cy="84" r="11" fill="#ffffff"/>'
        '<circle cx="80" cy="76" r="11" fill="#ffffff"/>'
    )
    return svg(d, b + g)


# ---------------------------------------------------------------- Row 2
def icon_calendar():
    d, b = squircle("cl", "#f8f9fc", "#e6e9f2", "#d4d9e8")
    g = (
        '<path d="M8 38 Q8 8 38 8 H90 Q120 8 120 38 V44 H8 Z" fill="#2f7dff"/>'
        '<circle cx="42" cy="24" r="5" fill="#ffffff"/>'
        '<circle cx="86" cy="24" r="5" fill="#ffffff"/>'
        '<text x="64" y="92" text-anchor="middle" font-family="Inter, sans-serif" font-size="48" font-weight="700" fill="#272b3b">31</text>'
    )
    return svg(d, b + g)


def icon_resources():
    d, b = squircle("rs", "#2fd88e", "#10b981", "#0b8763")
    g = (
        '<rect x="26" y="34" width="76" height="60" rx="14" fill="#ffffff" fill-opacity="0.22"/>'
        '<path d="M30 68 H48 L57 46 L68 86 L77 60 L83 68 H98" fill="none" stroke="#ffffff" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>'
    )
    return svg(d, b + g)


def icon_notes():
    d, b = squircle("nt", "#ffae3b", "#ff7a2f", "#f0542c")
    g = (
        '<rect x="34" y="28" width="60" height="72" rx="12" fill="#fff4e0"/>'
        '<path d="M46 46 H82 M46 60 H82 M46 74 H70" stroke="#ff8236" stroke-width="5.5" stroke-linecap="round"/>'
    )
    return svg(d, b + g)


def icon_mail():
    d, b = squircle("ml", "#3b8cff", "#2563eb", "#1d4ed8")
    g = (
        '<rect x="26" y="38" width="76" height="52" rx="10" fill="#ffffff"/>'
        '<path d="M30 43 L64 68 L98 43" fill="none" stroke="#2563eb" stroke-width="6" stroke-linecap="round" stroke-linejoin="round"/>'
    )
    return svg(d, b + g)


def icon_weather():
    d, b = squircle("wt", "#3fa9ff", "#1e7eff", "#1457d9")
    g = (
        '<circle cx="72" cy="50" r="18" fill="#ffd447"/>'
        '<path d="M36 86 H84 A16 16 0 0 0 84 54 A22 22 0 0 0 42 58 A14 14 0 0 0 36 86 Z" fill="#ffffff"/>'
    )
    return svg(d, b + g)


def icon_maps():
    d, b = squircle("mp", "#ffffff", "#f1f4fa", "#dde3f0")
    g = (
        '<path d="M64 26 C46 26 32 40 32 58 C32 82 64 102 64 102 C64 102 96 82 96 58 C96 40 82 26 64 26 Z" fill="#ef4444"/>'
        '<path d="M64 26 C82 26 96 40 96 58 C96 68 90 78 82 86 L64 60 Z" fill="#22c55e" opacity="0.85"/>'
        '<path d="M32 58 C32 40 46 26 64 26 V60 L38 76 C34 70 32 64 32 58 Z" fill="#3b82f6" opacity="0.85"/>'
        '<circle cx="64" cy="56" r="12" fill="#ffffff"/>'
    )
    return svg(d, b + g)


def icon_video():
    d, b = squircle("vd", "#8b5cf6", "#6d28d9", "#4c1d95")
    g = '<path d="M48 38 L92 64 L48 90 Z" fill="#ffffff" stroke="#ffffff" stroke-width="5" stroke-linejoin="round"/>'
    return svg(d, b + g)


def icon_camera():
    d, b = squircle("cm", "#f8fafc", "#e2e8f0", "#cbd5e1")
    g = (
        '<circle cx="64" cy="64" r="30" fill="#1e293b"/>'
        '<circle cx="64" cy="64" r="20" fill="#334155"/>'
        '<circle cx="64" cy="64" r="12" fill="#0f172a"/>'
        '<circle cx="57" cy="56" r="4" fill="#93c5fd" opacity="0.8"/>'
        '<circle cx="96" cy="32" r="7" fill="#ef4444"/>'
    )
    return svg(d, b + g)


# ---------------------------------------------------------------- Row 3
def icon_clock():
    d, b = squircle("ck", "#1e2a4a", "#141c33", "#0c1121")
    g = (
        '<circle cx="64" cy="64" r="36" fill="none" stroke="#334155" stroke-width="4"/>'
        '<path d="M64 64 V38" stroke="#f28a7b" stroke-width="6" stroke-linecap="round"/>'
        '<path d="M64 64 L84 52" stroke="#ffffff" stroke-width="6" stroke-linecap="round"/>'
        '<circle cx="64" cy="64" r="5" fill="#ffffff"/>'
    )
    return svg(d, b + g)


def icon_contacts():
    d, b = squircle("ct", "#22d3ee", "#0ea5a5", "#0d7480")
    g = (
        '<circle cx="64" cy="48" r="16" fill="#ffffff"/>'
        '<path d="M32 94 C32 74 96 74 96 94 Z" fill="#ffffff"/>'
    )
    return svg(d, b + g)


def icon_phone():
    d, b = squircle("ph", "#34d399", "#16a34a", "#15803d")
    g = (
        '<path d="M40 36 L52 48 L45 58 C51 69 59 77 70 83 L80 76 L92 88 L82 96 C58 96 32 70 32 46 Z" '
        'fill="#ffffff"/>'
    )
    return svg(d, b + g)


def icon_messages():
    d, b = squircle("ms", "#38bdf8", "#2563eb", "#1d4ed8")
    g = (
        '<path d="M30 58 C30 40 46 30 64 30 C82 30 98 40 98 58 C98 76 82 86 64 86 H52 L34 98 L40 80 C34 74 30 67 30 58 Z" fill="#ffffff"/>'
        '<circle cx="50" cy="58" r="5" fill="#2563eb"/>'
        '<circle cx="64" cy="58" r="5" fill="#2563eb"/>'
        '<circle cx="78" cy="58" r="5" fill="#2563eb"/>'
    )
    return svg(d, b + g)


def icon_recorder():
    d, b = squircle("rc", "#ff5f56", "#e11d48", "#be123c")
    bars = [(36, 56, 72), (46, 46, 82), (56, 36, 92), (66, 42, 86), (76, 32, 96), (86, 48, 80), (96, 56, 72)]
    g = "".join(
        f'<path d="M{x} {y1} V{y2}" stroke="#ffffff" stroke-width="6" stroke-linecap="round"/>'
        for x, y1, y2 in bars
    )
    return svg(d, b + g)


def icon_podcast():
    d, b = squircle("pc", "#a855f7", "#7e22ce", "#581c87")
    g = (
        '<circle cx="64" cy="56" r="9" fill="#ffffff"/>'
        '<path d="M64 65 V94" stroke="#ffffff" stroke-width="7" stroke-linecap="round"/>'
        '<path d="M44 68 A24 24 0 1 1 84 68" fill="none" stroke="#ffffff" stroke-width="5.5" stroke-linecap="round"/>'
        '<path d="M32 74 A36 36 0 1 1 96 74" fill="none" stroke="#ffffff" stroke-opacity="0.7" stroke-width="5" stroke-linecap="round"/>'
    )
    return svg(d, b + g)


def icon_games():
    d, b = squircle("gm", "#ff7a59", "#f95738", "#e03e2d")
    g = (
        '<rect x="28" y="46" width="72" height="38" rx="19" fill="#ffffff"/>'
        '<path d="M44 65 H56 M50 59 V71" stroke="#f95738" stroke-width="5" stroke-linecap="round"/>'
        '<circle cx="76" cy="61" r="4" fill="#f95738"/>'
        '<circle cx="84" cy="69" r="4" fill="#f95738"/>'
    )
    return svg(d, b + g)


def icon_paint():
    d, b = squircle("pt", "#22d3ee", "#06b6d4", "#0e7490")
    g = (
        '<path d="M64 30 C42 30 28 46 28 66 C28 84 42 96 58 96 C66 96 68 90 66 84 C64 78 68 74 74 74 H82 C94 74 100 66 100 56 C100 40 84 30 64 30 Z" fill="#ffffff"/>'
        '<circle cx="46" cy="58" r="6" fill="#06b6d4"/>'
        '<circle cx="58" cy="44" r="6" fill="#06b6d4"/>'
        '<circle cx="76" cy="44" r="6" fill="#06b6d4"/>'
        '<circle cx="84" cy="58" r="6" fill="#06b6d4"/>'
    )
    return svg(d, b + g)


# ---------------------------------------------------------------- Row 4
def icon_draw():
    d, b = squircle("dr", "#818cf8", "#6366f1", "#4338ca")
    g = (
        '<path d="M84 30 L96 42 L60 78 C54 88 42 94 34 94 C36 84 42 74 48 66 Z" fill="#ffffff"/>'
    )
    return svg(d, b + g)


def icon_archive():
    d, b = squircle("ar", "#fcd34d", "#fbbf24", "#f59e0b")
    g = (
        '<path d="M26 42 Q26 34 34 34 H52 L60 42 H94 Q102 42 102 50 V88 Q102 96 94 96 H34 Q26 96 26 88 Z" fill="#fffbeb"/>'
        '<rect x="59" y="42" width="10" height="54" rx="2" fill="#d97706"/>'
        '<path d="M56 52 H72 M56 62 H72 M56 72 H72 M56 82 H72" stroke="#d97706" stroke-width="3.5" stroke-linecap="round"/>'
    )
    return svg(d, b + g)


def icon_cloud():
    d, b = squircle("cd", "#38bdf8", "#2563eb", "#1e40af")
    g = '<path d="M36 82 H88 A16 16 0 0 0 88 50 A22 22 0 0 0 44 54 A15 15 0 0 0 36 82 Z" fill="#ffffff"/>'
    return svg(d, b + g)


def icon_security():
    d, b = squircle("sc", "#34d399", "#10b981", "#047857")
    g = (
        '<path d="M64 26 L94 38 V62 C94 82 64 98 64 98 C64 98 34 82 34 62 V38 Z" fill="#ffffff"/>'
        '<path d="M50 62 L60 72 L79 52" fill="none" stroke="#10b981" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>'
    )
    return svg(d, b + g)


def icon_home():
    d, b = squircle("hm", "#60a5fa", "#3b82f6", "#2563eb")
    g = (
        '<path d="M32 62 L64 34 L96 62 V92 Q96 98 90 98 H74 V72 H54 V98 H38 Q32 98 32 92 Z" fill="#ffffff"/>'
    )
    return svg(d, b + g)


def icon_network():
    d, b = squircle("nw", "#818cf8", "#4f46e5", "#3730a3")
    s = 'fill="none" stroke="#ffffff" stroke-width="5" stroke-linecap="round"'
    g = (
        f'<circle cx="64" cy="64" r="32" {s}/>'
        f'<ellipse cx="64" cy="64" rx="14" ry="32" {s}/>'
        f'<path d="M32 64 H96 M38 46 H90 M38 82 H90" {s}/>'
    )
    return svg(d, b + g)


def icon_bluetooth():
    d, b = squircle("bt", "#3b82f6", "#2563eb", "#1d4ed8")
    g = (
        '<path d="M46 46 L82 82 L64 98 V30 L82 46 L46 82" fill="none" stroke="#ffffff" '
        'stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>'
    )
    return svg(d, b + g)


def icon_wifi():
    d, b = squircle("wf", "#2dd4bf", "#0d9488", "#0f766e")
    g = (
        '<circle cx="64" cy="86" r="7" fill="#ffffff"/>'
        '<path d="M48 70 A22 22 0 0 1 80 70" fill="none" stroke="#ffffff" stroke-width="7" stroke-linecap="round"/>'
        '<path d="M34 54 A42 42 0 0 1 94 54" fill="none" stroke="#ffffff" stroke-width="7" stroke-linecap="round"/>'
    )
    return svg(d, b + g)


# ---------------------------------------------------------------- Row 5
def icon_power():
    d, b = squircle("pw", "#4b5563", "#374151", "#1f2937")
    g = (
        '<path d="M64 32 V60" stroke="#ffffff" stroke-width="8" stroke-linecap="round"/>'
        '<path d="M46 42 A30 30 0 1 0 82 42" fill="none" stroke="#ffffff" stroke-width="8" stroke-linecap="round"/>'
    )
    return svg(d, b + g)


def icon_updates():
    d, b = squircle("up", "#34d399", "#059669", "#047857")
    g = (
        '<path d="M40 54 A28 28 0 0 1 88 46" fill="none" stroke="#ffffff" stroke-width="8" stroke-linecap="round"/>'
        '<path d="M88 32 V48 H72" fill="none" stroke="#ffffff" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>'
        '<path d="M88 74 A28 28 0 0 1 40 82" fill="none" stroke="#ffffff" stroke-width="8" stroke-linecap="round"/>'
        '<path d="M40 96 V80 H56" fill="none" stroke="#ffffff" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>'
    )
    return svg(d, b + g)


def icon_help():
    d, b = squircle("hp", "#fb923c", "#f97316", "#ea580c")
    g = (
        '<path d="M48 48 A16 16 0 1 1 70 64 C65 67 64 70 64 76" fill="none" stroke="#ffffff" stroke-width="8.5" stroke-linecap="round"/>'
        '<circle cx="64" cy="92" r="6" fill="#ffffff"/>'
    )
    return svg(d, b + g)


def icon_monitor():
    d, b = squircle("mn", "#2dd4bf", "#0891b2", "#0e7490")
    g = (
        '<rect x="28" y="34" width="72" height="58" rx="12" fill="none" stroke="#ffffff" stroke-width="5"/>'
        '<path d="M34 68 H48 L56 48 L66 80 L76 56 L82 68 H94" fill="none" stroke="#ffffff" stroke-width="6" stroke-linecap="round" stroke-linejoin="round"/>'
    )
    return svg(d, b + g)


def icon_printers():
    d, b = squircle("pr", "#60a5fa", "#2563eb", "#1d4ed8")
    g = (
        '<rect x="42" y="28" width="44" height="22" rx="5" fill="#e0f2fe"/>'
        '<rect x="28" y="48" width="72" height="34" rx="10" fill="#ffffff"/>'
        '<rect x="42" y="68" width="44" height="28" rx="5" fill="#dbeafe"/>'
    )
    return svg(d, b + g)


def icon_displays():
    d, b = squircle("dp", "#818cf8", "#6366f1", "#4f46e5")
    g = (
        '<rect x="28" y="34" width="72" height="48" rx="10" fill="#ffffff"/>'
        '<rect x="34" y="40" width="60" height="36" rx="6" fill="#6366f1" opacity="0.25"/>'
        '<path d="M50 94 H78 M64 82 V94" stroke="#ffffff" stroke-width="7" stroke-linecap="round"/>'
    )
    return svg(d, b + g)


def icon_sound():
    d, b = squircle("sd", "#34d399", "#10b981", "#059669")
    g = (
        '<path d="M34 52 H48 L68 36 V92 L48 76 H34 Z" fill="#ffffff"/>'
        '<path d="M79 50 A18 18 0 0 1 79 78" fill="none" stroke="#ffffff" stroke-width="6.5" stroke-linecap="round"/>'
        '<path d="M89 40 A32 32 0 0 1 89 88" fill="none" stroke="#ffffff" stroke-width="6" stroke-linecap="round"/>'
    )
    return svg(d, b + g)


def icon_accessibility():
    d, b = squircle("ac", "#38bdf8", "#2563eb", "#1d4ed8")
    g = (
        '<circle cx="64" cy="36" r="9" fill="#ffffff"/>'
        '<path d="M38 52 H90 M64 52 V74 M64 74 L48 96 M64 74 L80 96" fill="none" stroke="#ffffff" stroke-width="7.5" stroke-linecap="round" stroke-linejoin="round"/>'
    )
    return svg(d, b + g)


def icon_trash():
    d, b = squircle("tr", "#f3f4f6", "#e5e7eb", "#cbd5e1")
    g = (
        '<path d="M44 48 H84 L80 92 Q79 98 73 98 H55 Q49 98 48 92 Z" fill="#64748b"/>'
        '<rect x="38" y="40" width="52" height="7" rx="3.5" fill="#475569"/>'
        '<rect x="54" y="32" width="20" height="8" rx="4" fill="#475569"/>'
    )
    return svg(d, b + g)


ICONS = {
    # Primary app icons + freedesktop/KDE aliases
    "arcos-files": (icon_files, ["org.kde.dolphin", "system-file-manager", "folder"]),
    "arcos-browser": (icon_browser, ["chromium", "google-chrome", "firefox", "internet-web-browser"]),
    "arcos-settings": (icon_settings, ["systemsettings", "preferences-system", "org.gnome.Settings"]),
    "arcos-store": (icon_store, ["system-software-install", "plasmadiscover", "org.kde.discover"]),
    "arcos-terminal": (icon_terminal, ["konsole", "org.kde.konsole", "utilities-terminal"]),
    "arcos-calculator": (icon_calculator, ["kcalc", "org.kde.kcalc", "accessories-calculator"]),
    "arcos-gallery": (icon_gallery, ["gwenview", "org.kde.gwenview", "image-viewer"]),
    "arcos-music": (icon_music, ["elisa", "org.kde.elisa", "multimedia-audio-player"]),
    "arcos-calendar": (icon_calendar, ["korganizer", "office-calendar", "merkuro-calendar"]),
    "arcos-resources": (icon_resources, ["resources", "net.nokyan.Resources", "utilities-system-monitor"]),
    "arcos-notes": (icon_notes, ["kate", "org.kde.kate", "kwrite", "accessories-text-editor"]),
    "arcos-mail": (icon_mail, ["kmail", "internet-mail", "thunderbird"]),
    "arcos-weather": (icon_weather, ["kweather", "weather-few-clouds"]),
    "arcos-maps": (icon_maps, ["marble", "org.kde.marble"]),
    "arcos-video": (icon_video, ["vlc", "org.kde.haruna", "multimedia-video-player"]),
    "arcos-camera": (icon_camera, ["kamoso", "org.kde.kamoso", "camera-photo"]),
    "arcos-clock": (icon_clock, ["kclock", "org.kde.kclock", "preferences-system-time"]),
    "arcos-contacts": (icon_contacts, ["kaddressbook", "x-office-address-book"]),
    "arcos-phone": (icon_phone, ["call-start"]),
    "arcos-messages": (icon_messages, ["neochat", "internet-chat"]),
    "arcos-recorder": (icon_recorder, ["krecorder", "audio-input-microphone"]),
    "arcos-podcast": (icon_podcast, ["kasts", "org.kde.kasts"]),
    "arcos-games": (icon_games, ["steam", "applications-games", "lutris"]),
    "arcos-paint": (icon_paint, ["kolourpaint", "applications-graphics"]),
    "arcos-draw": (icon_draw, ["krita", "org.kde.krita"]),
    "arcos-archive": (icon_archive, ["ark", "org.kde.ark", "utilities-file-archiver"]),
    "arcos-cloud": (icon_cloud, ["nextcloud", "folder-cloud"]),
    "arcos-security": (icon_security, ["security-high"]),
    "arcos-home": (icon_home, ["user-home"]),
    "arcos-network": (icon_network, ["preferences-system-network", "network-workgroup"]),
    "arcos-bluetooth": (icon_bluetooth, ["preferences-system-bluetooth", "network-bluetooth"]),
    "arcos-wifi": (icon_wifi, ["network-wireless"]),
    "arcos-power": (icon_power, ["system-shutdown", "preferences-system-power-management"]),
    "arcos-updates": (icon_updates, ["system-software-update"]),
    "arcos-help": (icon_help, ["system-help", "help-contents"]),
    "arcos-monitor": (icon_monitor, ["plasma-systemmonitor", "org.kde.plasma-systemmonitor"]),
    "arcos-printers": (icon_printers, ["printer", "preferences-devices-printer"]),
    "arcos-displays": (icon_displays, ["preferences-desktop-display", "video-display"]),
    "arcos-sound": (icon_sound, ["preferences-desktop-sound", "audio-volume-high"]),
    "arcos-accessibility": (icon_accessibility, ["preferences-desktop-accessibility"]),
    "arcos-trash": (icon_trash, ["user-trash", "user-trash-full"]),
}


INDEX_THEME = """[Icon Theme]
Name=ArcOS-Sonora
Comment=ArcOS Sonora gradient squircle icon theme by Fuzion
Inherits=Papirus-Dark,Papirus,breeze-dark,breeze,hicolor
Directories=scalable/apps,256x256/apps,scalable/places

[256x256/apps]
Size=256
Context=Applications
Type=Scalable
MinSize=16
MaxSize=512

[scalable/places]
Size=128
Context=Places
Type=Scalable
MinSize=16
MaxSize=512

[scalable/apps]
Size=128
Context=Applications
Type=Scalable
MinSize=16
MaxSize=512
"""


# ---------------------------------------------------------------- folders (file manager design)
FOLDER_COLORS = {"blue": ("#1f8fc4", "#35aeea"), "red": ("#b82a17", "#dd442b"), "orange": ("#b85214", "#de6b2b"),
                 "yellow": ("#bd741c", "#e8a030"), "violet": ("#5a47a6", "#7253cc"), "green": ("#57a329", "#74d23f")}
FOLDER_NAMES = ["folder", "inode-directory", "folder-open", "user-home", "user-desktop", "folder-documents",
                "folder-download", "folder-downloads", "folder-music", "folder-pictures", "folder-videos",
                "folder-templates", "folder-publicshare", "folder-remote", "folder-network", "folder-games"]
# The Files app uses the blue folder
GENERIC_NAMES = {"system", "user", "users", "audio", "video", "edit", "application", "preferences", "input",
                 "network", "media", "list", "view", "document", "folder", "text", "image", "software",
                 "package", "mail", "help", "call", "appointment", "phone", "battery", "doc", "desktop", "trash"}
FILE_MANAGER_NAMES = ["system-file-manager", "org.kde.dolphin", "dolphin"]


def folder(color):
    tab, front = FOLDER_COLORS[color]
    return svg("", f'<path d="M8 30q0-12 12-12h24q6 0 10 5l5 7h49q12 0 12 12v46H8z" fill="{tab}"/>'
                   f'<rect x="8" y="30" width="112" height="80" rx="11" fill="{front}"/>')


def add_supplied_icons(out, apps_dir):
    """Folder icons, then the hand-picked PNGs in icons/apps (they replace the drawn ones)."""
    places = os.path.join(out, "scalable", "places")
    png_dir = os.path.join(out, "256x256", "apps")
    os.makedirs(places, exist_ok=True)
    os.makedirs(png_dir, exist_ok=True)

    def write(directory, name, data):
        path = os.path.join(directory, name + ".svg")
        if os.path.lexists(path):
            os.remove(path)
        with open(path, "w", encoding="utf-8") as f:
            f.write(data)

    for color in FOLDER_COLORS:
        write(places, "folder-" + color, folder(color))
    for name in FOLDER_NAMES:
        write(places, name, folder("blue"))
    for name in FILE_MANAGER_NAMES:
        write(apps_dir, name, folder("blue"))

    source = os.path.join(os.path.dirname(os.path.abspath(__file__)), "icons")
    # the whole supplied pack, so apps installed later match too; the picks in map.json come after and win
    with zipfile.ZipFile(os.path.join(source, "pack.zip")) as pack:
        for member in pack.namelist():
            name = os.path.basename(member)
            if name != member or not name.endswith(".png") or name[:-4] in GENERIC_NAMES:
                continue
            old = os.path.join(apps_dir, name[:-4] + ".svg")
            if os.path.lexists(old) and name[:-4] not in FILE_MANAGER_NAMES:
                os.remove(old)
            pack.extract(member, png_dir)
    with open(os.path.join(source, "map.json"), encoding="utf-8") as f:
        aliases = json.load(f)
    for name, others in aliases.items():
        for target in [name] + others:
            old = os.path.join(apps_dir, target + ".svg")
            if os.path.lexists(old):
                os.remove(old)
            shutil.copyfile(os.path.join(source, "apps", name + ".png"), os.path.join(png_dir, target + ".png"))


def main():
    if len(sys.argv) != 2:
        print("Usage: python3 arcos_icons.py OUTPUT_DIR", file=sys.stderr)
        sys.exit(1)
    out = sys.argv[1]
    apps_dir = os.path.join(out, "scalable", "apps")
    logo_dir = os.path.join(out, "logo")
    os.makedirs(apps_dir, exist_ok=True)
    os.makedirs(logo_dir, exist_ok=True)

    with open(os.path.join(out, "index.theme"), "w", encoding="utf-8") as f:
        f.write(INDEX_THEME)

    with open(os.path.join(logo_dir, "arcos-logo.svg"), "w", encoding="utf-8") as f:
        f.write(logo_arc())
    with open(os.path.join(logo_dir, "arcos-logo-mono.svg"), "w", encoding="utf-8") as f:
        f.write(logo_arc_mono())

    count = 0
    for name, (fn, aliases) in ICONS.items():
        path = os.path.join(apps_dir, f"{name}.svg")
        with open(path, "w", encoding="utf-8") as f:
            f.write(fn())
        count += 1
        for alias in aliases:
            link = os.path.join(apps_dir, f"{alias}.svg")
            if os.path.lexists(link):
                os.remove(link)
            os.symlink(f"{name}.svg", link)

    add_supplied_icons(out, apps_dir)
    print(f"Generated {count} ArcOS Sonora icons + aliases in {out}")


if __name__ == "__main__":
    main()
