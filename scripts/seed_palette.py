#!/usr/bin/env python3
"""Generate an HTML preview of the Material 3 colour scheme for a seed colour.

Reproduces Flutter's ``ColorScheme.fromSeed(seedColor: ..., brightness: ...)``
(Material spec 2021, contrast 0). The default variant is ``tonalSpot``, the
same default Flutter uses. Pass ``--variant`` to match
``dynamicSchemeVariant:``.

Requires: pip install materialyoucolor

Examples:
    scripts/seed_palette.py A32100
    scripts/seed_palette.py "#A32100" --variant tonalSpot,fidelity --open
    scripts/seed_palette.py A32100 --variant all -o /tmp/palette.html
"""

import argparse
import html
import sys
import webbrowser
from pathlib import Path

try:
    from materialyoucolor.dynamiccolor.dynamic_scheme import DynamicScheme
    from materialyoucolor.dynamiccolor.material_dynamic_colors import (
        MaterialDynamicColors,
    )
    from materialyoucolor.dynamiccolor.variant import Variant
    from materialyoucolor.hct.hct import Hct
except ImportError:
    sys.exit("Missing dependency. Install it with:  pip install materialyoucolor")

# Flutter DynamicSchemeVariant name -> materialyoucolor Variant
VARIANTS = {
    "tonalSpot": Variant.TONAL_SPOT,
    "fidelity": Variant.FIDELITY,
    "content": Variant.CONTENT,
    "vibrant": Variant.VIBRANT,
    "expressive": Variant.EXPRESSIVE,
    "neutral": Variant.NEUTRAL,
    "monochrome": Variant.MONOCHROME,
    "rainbow": Variant.RAINBOW,
    "fruitSalad": Variant.FRUIT_SALAD,
}

# (group title, [(Flutter ColorScheme name, library name, paired "on" library name)])
# A paired name of None picks black or white text by contrast.
GROUPS = [
    ("Primary", [
        ("primary", "primary", "onPrimary"),
        ("onPrimary", "onPrimary", "primary"),
        ("primaryContainer", "primaryContainer", "onPrimaryContainer"),
        ("onPrimaryContainer", "onPrimaryContainer", "primaryContainer"),
        ("inversePrimary", "inversePrimary", "inverseSurface"),
    ]),
    ("Secondary", [
        ("secondary", "secondary", "onSecondary"),
        ("onSecondary", "onSecondary", "secondary"),
        ("secondaryContainer", "secondaryContainer", "onSecondaryContainer"),
        ("onSecondaryContainer", "onSecondaryContainer", "secondaryContainer"),
    ]),
    ("Tertiary", [
        ("tertiary", "tertiary", "onTertiary"),
        ("onTertiary", "onTertiary", "tertiary"),
        ("tertiaryContainer", "tertiaryContainer", "onTertiaryContainer"),
        ("onTertiaryContainer", "onTertiaryContainer", "tertiaryContainer"),
    ]),
    ("Error", [
        ("error", "error", "onError"),
        ("onError", "onError", "error"),
        ("errorContainer", "errorContainer", "onErrorContainer"),
        ("onErrorContainer", "onErrorContainer", "errorContainer"),
    ]),
    ("Surface", [
        ("surfaceDim", "surfaceDim", "onSurface"),
        ("surface", "surface", "onSurface"),
        ("surfaceBright", "surfaceBright", "onSurface"),
        ("surfaceContainerLowest", "surfaceContainerLowest", "onSurface"),
        ("surfaceContainerLow", "surfaceContainerLow", "onSurface"),
        ("surfaceContainer", "surfaceContainer", "onSurface"),
        ("surfaceContainerHigh", "surfaceContainerHigh", "onSurface"),
        ("surfaceContainerHighest", "surfaceContainerHighest", "onSurface"),
        ("onSurface", "onSurface", "surface"),
        ("onSurfaceVariant", "onSurfaceVariant", "surface"),
    ]),
    ("Outline & inverse", [
        ("outline", "outline", "surface"),
        ("outlineVariant", "outlineVariant", "onSurface"),
        ("inverseSurface", "inverseSurface", "inverseOnSurface"),
        ("onInverseSurface", "inverseOnSurface", "inverseSurface"),
        ("surfaceTint", "surfaceTint", "onPrimary"),
        ("shadow", "shadow", None),
        ("scrim", "scrim", None),
    ]),
    ("Fixed", [
        ("primaryFixed", "primaryFixed", "onPrimaryFixed"),
        ("primaryFixedDim", "primaryFixedDim", "onPrimaryFixed"),
        ("onPrimaryFixed", "onPrimaryFixed", "primaryFixed"),
        ("onPrimaryFixedVariant", "onPrimaryFixedVariant", "primaryFixed"),
        ("secondaryFixed", "secondaryFixed", "onSecondaryFixed"),
        ("secondaryFixedDim", "secondaryFixedDim", "onSecondaryFixed"),
        ("onSecondaryFixed", "onSecondaryFixed", "secondaryFixed"),
        ("onSecondaryFixedVariant", "onSecondaryFixedVariant", "secondaryFixed"),
        ("tertiaryFixed", "tertiaryFixed", "onTertiaryFixed"),
        ("tertiaryFixedDim", "tertiaryFixedDim", "onTertiaryFixed"),
        ("onTertiaryFixed", "onTertiaryFixed", "tertiaryFixed"),
        ("onTertiaryFixedVariant", "onTertiaryFixedVariant", "tertiaryFixed"),
    ]),
]

PALETTES = [
    ("primary", "primary_palette"),
    ("secondary", "secondary_palette"),
    ("tertiary", "tertiary_palette"),
    ("neutral", "neutral_palette"),
    ("neutralVariant", "neutral_variant_palette"),
    ("error", "error_palette"),
]
TONES = [0, 10, 20, 30, 40, 50, 60, 70, 80, 90, 95, 98, 99, 100]

SPEC = "2021"  # what Flutter's ColorScheme.fromSeed uses
COLORS = {c.name: c for c in MaterialDynamicColors(spec=SPEC).all_colors}


def hex_of(argb):
    return "#%06X" % (argb & 0xFFFFFF)


def contrast_text(hex_color):
    r, g, b = (int(hex_color[i:i + 2], 16) for i in (1, 3, 5))
    return "#000000" if (0.299 * r + 0.587 * g + 0.114 * b) > 140 else "#FFFFFF"


def parse_seed(text):
    s = text.strip().lstrip("#")
    if s.lower().startswith("0x"):
        s = s[2:]
    if len(s) == 8:  # AARRGGBB, as in Flutter's Color(0xFFA32100)
        s = s[2:]
    if len(s) != 6:
        raise argparse.ArgumentTypeError(f"not a hex colour: {text!r}")
    try:
        return 0xFF000000 | int(s, 16)
    except ValueError:
        raise argparse.ArgumentTypeError(f"not a hex colour: {text!r}")


def parse_variants(text):
    if text == "all":
        return list(VARIANTS)
    names = [v.strip() for v in text.split(",") if v.strip()]
    lookup = {k.lower(): k for k in VARIANTS}
    out = []
    for n in names:
        key = lookup.get(n.lower().replace("_", ""))
        if key is None:
            raise argparse.ArgumentTypeError(
                f"unknown variant {n!r}; choose from {', '.join(VARIANTS)} or 'all'"
            )
        out.append(key)
    return out


def build_scheme(seed, variant, dark):
    return DynamicScheme(
        source_color_hct=Hct.from_int(seed),
        variant=VARIANTS[variant],
        contrast_level=0.0,
        is_dark=dark,
        spec_version=SPEC,
    )


def render_mode(scheme, label):
    c = {name: hex_of(col.get_argb(scheme)) for name, col in COLORS.items()}
    parts = [
        f'<div class="mode" style="background:{c["surface"]};color:{c["onSurface"]};'
        f'--outline:{c["outlineVariant"]}">',
        f'<h3>{label}</h3>',
    ]
    for title, items in GROUPS:
        parts.append(f'<h4>{html.escape(title)}</h4><div class="grid">')
        for flutter_name, lib_name, on_name in items:
            bg = c[lib_name]
            fg = c[on_name] if on_name else contrast_text(bg)
            parts.append(
                f'<button class="sw" style="background:{bg};color:{fg}" data-hex="{bg}" '
                f'title="Click to copy {bg}"><span class="n">{flutter_name}</span>'
                f'<span class="h">{bg}</span></button>'
            )
        parts.append("</div>")
    parts.append("</div>")
    return "".join(parts)


def render_palettes(scheme):
    rows = []
    for label, attr in PALETTES:
        pal = getattr(scheme, attr)
        cells = []
        for t in TONES:
            h = hex_of(pal.tone(t))
            fg = "#000000" if t >= 60 else "#FFFFFF"
            cells.append(
                f'<button class="tone" style="background:{h};color:{fg}" data-hex="{h}" '
                f'title="{label} T{t}: {h}"><span>{t}</span><span class="h">{h}</span></button>'
            )
        rows.append(f'<div class="prow"><div class="plabel">{label}</div>'
                    f'<div class="tones">{"".join(cells)}</div></div>')
    return "".join(rows)


def render(seed, variants):
    seed_hex = hex_of(seed)
    sections = []
    for v in variants:
        light = build_scheme(seed, v, False)
        dark = build_scheme(seed, v, True)
        sections.append(
            f'<section><h2>{v}'
            f'{" <small>(Flutter default)</small>" if v == "tonalSpot" else ""}</h2>'
            f'<p class="code">ColorScheme.fromSeed(seedColor: Color(0xFF{seed_hex[1:]})'
            f'{"" if v == "tonalSpot" else f", dynamicSchemeVariant: DynamicSchemeVariant.{v}"})</p>'
            f'<div class="modes">{render_mode(light, "Light")}{render_mode(dark, "Dark")}</div>'
            f'<h4 class="ptitle">Tonal palettes</h4>{render_palettes(light)}'
            f'</section>'
        )

    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Seed Palette {seed_hex}</title>
<style>
:root {{ --bg:#f6f6f6; --fg:#1b1b1b; --muted:#666; --card:#fff; --line:#ddd; }}
@media (prefers-color-scheme: dark) {{
  :root {{ --bg:#141414; --fg:#eee; --muted:#999; --card:#1e1e1e; --line:#333; }}
}}
* {{ box-sizing:border-box; }}
body {{ margin:0; padding:24px 16px 64px; background:var(--bg); color:var(--fg);
  font:14px/1.4 system-ui, -apple-system, "Segoe UI", Roboto, sans-serif; }}
.wrap {{ max-width:1400px; margin:0 auto; }}
header {{ display:flex; align-items:center; gap:16px; margin-bottom:8px; }}
.seed {{ width:56px; height:56px; border-radius:16px; background:{seed_hex};
  border:1px solid var(--line); cursor:pointer; }}
h1 {{ margin:0; font-size:22px; }}
.sub {{ color:var(--muted); margin:2px 0 0; }}
section {{ background:var(--card); border:1px solid var(--line); border-radius:16px;
  padding:16px; margin-top:24px; }}
h2 {{ margin:0 0 4px; font-size:18px; }} h2 small {{ color:var(--muted); font-weight:400; font-size:13px; }}
.code {{ font:12px ui-monospace, monospace; color:var(--muted); margin:0 0 12px; overflow-wrap:anywhere; }}
.modes {{ display:grid; grid-template-columns:repeat(auto-fit, minmax(min(100%, 520px), 1fr)); gap:16px; }}
.mode {{ border-radius:12px; padding:12px 14px 16px; border:1px solid var(--outline); }}
.mode h3 {{ margin:0 0 4px; font-size:15px; }}
.mode h4 {{ margin:14px 0 6px; font-size:11px; font-weight:600; letter-spacing:.8px;
  text-transform:uppercase; opacity:.6; }}
.grid {{ display:grid; grid-template-columns:repeat(auto-fill, minmax(170px, 1fr)); gap:6px; }}
button {{ font:inherit; border:0; cursor:pointer; text-align:left; }}
.sw {{ min-height:64px; border-radius:10px; padding:8px 10px; display:flex; flex-direction:column;
  justify-content:space-between; outline:1px solid var(--outline); outline-offset:-1px; }}
.sw .n {{ font-size:12px; font-weight:600; overflow-wrap:anywhere; }}
.h {{ font:12px ui-monospace, monospace; }}
.ptitle {{ margin:20px 0 8px; font-size:11px; font-weight:600; letter-spacing:.8px;
  text-transform:uppercase; color:var(--muted); }}
.prow {{ display:flex; align-items:center; gap:10px; margin-bottom:4px; }}
.plabel {{ width:110px; flex:none; font-size:12px; color:var(--muted); }}
.tones {{ flex:1; display:grid; grid-template-columns:repeat({len(TONES)}, minmax(0, 1fr)); min-width:0; }}
.tone {{ height:48px; padding:4px; display:flex; flex-direction:column; justify-content:space-between;
  font-size:11px; }}
.tone .h {{ font-size:9px; overflow:hidden; text-overflow:ellipsis; white-space:nowrap; }}
.tone:first-child {{ border-radius:8px 0 0 8px; }} .tone:last-child {{ border-radius:0 8px 8px 0; }}
@media (max-width:700px) {{
  .prow {{ flex-direction:column; align-items:stretch; gap:2px; }}
  .tone .h {{ display:none; }}
}}
#toast {{ position:fixed; left:50%; bottom:24px; transform:translateX(-50%) translateY(80px);
  background:var(--fg); color:var(--bg); padding:8px 14px; border-radius:8px;
  font:13px ui-monospace, monospace; transition:transform .2s; pointer-events:none; }}
#toast.show {{ transform:translateX(-50%) translateY(0); }}
</style>
</head>
<body>
<div class="wrap">
<header>
  <button class="seed" data-hex="{seed_hex}" title="Seed {seed_hex}"></button>
  <div><h1>Seed {seed_hex}</h1>
  <p class="sub">Material 3 colour scheme (spec {SPEC}, as in Flutter's ColorScheme.fromSeed). Click any swatch to copy its hex value.</p></div>
</header>
{"".join(sections)}
</div>
<div id="toast"></div>
<script>
const toast = document.getElementById('toast');
let t;
document.addEventListener('click', e => {{
  const el = e.target.closest('[data-hex]');
  if (!el) return;
  const hex = el.dataset.hex;
  const done = () => {{
    toast.textContent = 'Copied ' + hex;
    toast.classList.add('show');
    clearTimeout(t); t = setTimeout(() => toast.classList.remove('show'), 1200);
  }};
  if (navigator.clipboard) navigator.clipboard.writeText(hex).then(done, done); else done();
}});
</script>
</body>
</html>
"""


def main():
    ap = argparse.ArgumentParser(
        description="Generate an HTML preview of the Material 3 scheme for a seed colour.")
    ap.add_argument("seed", type=parse_seed,
                    help="seed colour: RRGGBB, #RRGGBB or 0xAARRGGBB")
    ap.add_argument("-v", "--variant", type=parse_variants, default=["tonalSpot"],
                    help="comma-separated Flutter DynamicSchemeVariant names, or 'all' "
                         f"(default: tonalSpot). Choices: {', '.join(VARIANTS)}")
    ap.add_argument("-o", "--output", type=Path,
                    help="output HTML file (default: seed_palette_<HEX>.html in the current dir)")
    ap.add_argument("--open", action="store_true", help="open the result in the browser")
    args = ap.parse_args()

    out = args.output or Path(f"seed_palette_{hex_of(args.seed)[1:]}.html")
    out.write_text(render(args.seed, args.variant), encoding="utf-8")
    print(f"Wrote {out.resolve()}")
    if args.open:
        webbrowser.open(out.resolve().as_uri())


if __name__ == "__main__":
    main()
