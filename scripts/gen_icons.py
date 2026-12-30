#!/usr/bin/env python3
"""Compile the browse window's Lucide icons into Blood canvas strokes.

Sources live in browse/icons/src/<name>.svg (Lucide, ISC; see
browse/icons/LICENSE-lucide.txt). Output is browse/icons.blood:
paint_lucide_icon() draws each icon's 24x24 stroke geometry with
pkg/ui's canvas (lines and arcs, round caps), scaled to the size
token the caller passes and inked with the caller's color.

Why not PNGs through View.icon? IconKind.File is the Finder icon
for a path (NSWorkspace iconForFile on macOS, a placeholder glyph
on Linux) — a loose .png/.icns renders as a generic document, never
its contents. Canvas strokes are the mechanism that actually draws
arbitrary icon geometry on both platforms, and they stay crisp at
any size with no assets to bundle or resolve at runtime.

Regenerate after adding or updating a source SVG:

    python3 scripts/gen_icons.py

Stdlib only. Supports the SVG subset Lucide uses here: path
(M/L/H/V/Z/A, absolute and relative), circle, and rect (rx ok).
Anything else is a hard error, not a silently dropped shape.
"""
import math
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC_DIR = ROOT / "browse" / "icons" / "src"
OUT = ROOT / "browse" / "icons.blood"
TAU = 2.0 * math.pi


def fmt(x: float) -> str:
    s = f"{x:.4f}".rstrip("0").rstrip(".")
    if s in ("-0", ""):
        s = "0"
    return s if "." in s else s + ".0"


def pt(x: float, y: float) -> str:
    return f"icon_pt({fmt(x)}, {fmt(y)}, k)"


def line(a, b) -> str:
    return f"c.line({pt(*a)}, {pt(*b)}, st)"


def arc(center, r: float, a0: float, a1: float) -> str:
    return f"c.arc({pt(*center)}, {fmt(r)} * k, {fmt(a0)}, {fmt(a1)}, st)"


def svg_arc(p0, rx, ry, rot, large, sweep, p1):
    """SVG endpoint arc -> canvas center arc. Circular arcs only.

    Canvas angles follow point = center + r*(cos a, sin a) in
    y-down coordinates, so a positive sweep is clockwise on screen,
    matching SVG sweep=1.
    """
    if abs(rx - ry) > 1e-9 or rot % 360 != 0:
        raise ValueError(f"non-circular arc rx={rx} ry={ry} rot={rot}")
    r = rx
    hx, hy = (p0[0] - p1[0]) / 2.0, (p0[1] - p1[1]) / 2.0
    d2 = hx * hx + hy * hy
    if d2 > r * r:  # radius too small for the chord: SVG scales it up
        r = math.sqrt(d2)
    co = math.sqrt(max(0.0, (r * r - d2) / d2)) if d2 > 0 else 0.0
    if large == sweep:
        co = -co
    cx = co * hy + (p0[0] + p1[0]) / 2.0
    cy = -co * hx + (p0[1] + p1[1]) / 2.0
    a0 = math.atan2(p0[1] - cy, p0[0] - cx)
    a1 = math.atan2(p1[1] - cy, p1[0] - cx)
    delta = (a1 - a0) % TAU
    if sweep:
        if delta == 0:
            delta = TAU
    else:
        delta -= TAU
        if delta == 0:
            delta = -TAU
    # Self-check: sampled endpoints must land on p0/p1, and the
    # swept angle must agree with the large-arc flag.
    for ang, want in ((a0, p0), (a0 + delta, p1)):
        got = (cx + r * math.cos(ang), cy + r * math.sin(ang))
        if math.dist(got, want) > 1e-6:
            raise ValueError(f"arc conversion off: {got} != {want}")
    if (abs(delta) > math.pi) != bool(large) and abs(abs(delta) - math.pi) > 1e-9:
        raise ValueError("arc large-arc flag mismatch")
    return arc((cx, cy), r, a0, a0 + delta)


TOKEN = re.compile(r"[MLHVZmlhvzAa]|-?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?")


def parse_path(d: str):
    tokens = TOKEN.findall(d)
    if "".join(tokens) != re.sub(r"[\s,]", "", d):
        raise ValueError(f"unparsed path data: {d!r}")
    out = []
    i = 0
    cmd = None
    cur = (0.0, 0.0)
    start = (0.0, 0.0)

    def num() -> float:
        nonlocal i
        v = float(tokens[i])
        i += 1
        return v

    while i < len(tokens):
        if tokens[i].isalpha():
            cmd = tokens[i]
            i += 1
            if cmd in "Zz":
                if cur != start:
                    out.append(line(cur, start))
                cur = start
                cmd = None
                continue
        if cmd is None:
            raise ValueError(f"path data without command: {d!r}")
        rel = cmd.islower()
        op = cmd.upper()
        if op == "M":
            x, y = num(), num()
            cur = (cur[0] + x, cur[1] + y) if rel else (x, y)
            start = cur
            cmd = "l" if rel else "L"  # subsequent pairs are lineto
        elif op == "L":
            x, y = num(), num()
            nxt = (cur[0] + x, cur[1] + y) if rel else (x, y)
            out.append(line(cur, nxt))
            cur = nxt
        elif op == "H":
            x = num()
            nxt = (cur[0] + x, cur[1]) if rel else (x, cur[1])
            out.append(line(cur, nxt))
            cur = nxt
        elif op == "V":
            y = num()
            nxt = (cur[0], cur[1] + y) if rel else (cur[0], y)
            out.append(line(cur, nxt))
            cur = nxt
        elif op == "A":
            rx, ry, rot = num(), num(), num()
            large, sweep = int(num()), int(num())
            x, y = num(), num()
            nxt = (cur[0] + x, cur[1] + y) if rel else (x, y)
            out.append(svg_arc(cur, rx, ry, rot, large, sweep, nxt))
            cur = nxt
        else:
            raise ValueError(f"unsupported path command {cmd!r} in {d!r}")
    return out


def parse_rect(el):
    x, y = float(el.get("x", 0)), float(el.get("y", 0))
    w, h = float(el.get("width")), float(el.get("height"))
    rx = float(el.get("rx", 0))
    if rx == 0:
        corners = [(x, y), (x + w, y), (x + w, y + h), (x, y + h)]
        return [line(corners[i], corners[(i + 1) % 4]) for i in range(4)]
    return [
        line((x + rx, y), (x + w - rx, y)),
        arc((x + w - rx, y + rx), rx, -math.pi / 2, 0.0),
        line((x + w, y + rx), (x + w, y + h - rx)),
        arc((x + w - rx, y + h - rx), rx, 0.0, math.pi / 2),
        line((x + w - rx, y + h), (x + rx, y + h)),
        arc((x + rx, y + h - rx), rx, math.pi / 2, math.pi),
        line((x, y + h - rx), (x, y + rx)),
        arc((x + rx, y + rx), rx, math.pi, 3 * math.pi / 2),
    ]


def parse_svg(path: Path):
    root = ET.parse(path).getroot()
    if root.get("viewBox") != "0 0 24 24":
        raise ValueError(f"{path.name}: expected 24x24 viewBox")
    strokes = []
    for el in root:
        tag = el.tag.rsplit("}", 1)[-1]
        if tag == "path":
            strokes += parse_path(el.get("d"))
        elif tag == "circle":
            c = (float(el.get("cx")), float(el.get("cy")))
            strokes.append(arc(c, float(el.get("r")), 0.0, TAU))
        elif tag == "rect":
            strokes += parse_rect(el)
        else:
            raise ValueError(f"{path.name}: unsupported element <{tag}>")
    if not strokes:
        raise ValueError(f"{path.name}: no strokes")
    return strokes


def main() -> None:
    sources = sorted(SRC_DIR.glob("*.svg"))
    if not sources:
        sys.exit(f"error: no SVG sources in {SRC_DIR}")
    lines = [
        "namespace plasmoji_browse",
        "",
        "// GENERATED by scripts/gen_icons.py from browse/icons/src/*.svg",
        "// (Lucide, ISC license — see browse/icons/LICENSE-lucide.txt).",
        "// Do not hand-edit; regenerate after changing a source SVG.",
        "//",
        "// Each icon is its Lucide 24x24 stroke geometry drawn with",
        "// pkg/ui canvas strokes (round caps, stroke width 2 at 24pt,",
        "// scaled with the box), inked in the caller's color. Canvas",
        "// is the mechanism that actually renders icon geometry on",
        "// both platforms: IconKind.File is the Finder icon for a path,",
        "// so a loose PNG renders as a generic document (2026-12-30).",
        "",
        "priv fn icon_pt(x: f32, y: f32, k: f32) -> ui.canvas.Pt {",
        "    ui.canvas.Pt.new(x * k, y * k)",
        "}",
        "",
        "/// Paint the named Lucide icon into a size x size canvas box.",
        "/// Unknown names paint nothing (callers use known names only).",
        "pub fn paint_lucide_icon(",
        "    mut c: ui.canvas.Ctx,",
        "    name: str,",
        "    size: f32,",
        "    color: ui.Color,",
        ") {",
        "    let k = size / 24.0",
        "    let st = ui.canvas.StrokeStyle {",
        "        width: 2.0 * k,",
        "        ink: color,",
        "        caps: ui.CAP_ROUND,",
        "    }",
        "    match name {",
    ]
    for src in sources:
        strokes = parse_svg(src)
        lines.append(f'        "{src.stem}" => {{')
        lines += [f"            {s}" for s in strokes]
        lines.append("        }")
    lines += [
        "        _ => {}",
        "    }",
        "}",
        "",
    ]
    OUT.write_text("\n".join(lines))
    print(f"wrote {OUT.relative_to(ROOT)} ({len(sources)} icons)")


if __name__ == "__main__":
    main()
