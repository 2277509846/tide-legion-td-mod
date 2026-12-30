"""Build the one shared DST icon bank and a large / in-game size proof."""
from io import BytesIO
from pathlib import Path

from PIL import Image
from resvg_py import svg_to_bytes

from dst_anim import compile_anim

ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "art" / "elements"
NAMES = ("water", "fire", "ice", "thunder")


def build():
    symbols, animations = {}, {}
    proof = ['<svg xmlns="http://www.w3.org/2000/svg" width="544" height="202">',
             '<rect width="544" height="202" rx="16" fill="#151c25"/>']
    for i, name in enumerate(NAMES):
        svg = (ART / (name + ".svg")).read_text(encoding="utf8")
        png = svg_to_bytes(svg_string=svg, skip_system_fonts=True)
        symbols[name] = Image.open(BytesIO(png)).convert("RGBA")
        # Bake the two bar offsets into the pose so it stays screen-right at
        # all world rotations, even when its parent's facing changes.
        for prefix, scale, x in (("", 1, 0), ("aura_", .72, 141), ("boss_", .72, 228)):
            transform = (scale, 0, x, 0, scale, 0)
            animations[prefix + name] = {"all": [[(name, transform)]]}
        cx = 80 + i * 128
        proof.append(f'<rect x="{cx-56}" y="16" width="112" height="112" rx="16" fill="#39434b"/>')
        for x, y, size in ((cx-48, 24, 96), (cx-34, 149, 28), (cx+15, 154, 18)):
            proof.append(f'<g transform="translate({x} {y}) scale({size / 96})">{svg}</g>')
    proof.append("</svg>")
    (ART / "preview.png").write_bytes(svg_to_bytes(svg_string="".join(proof), skip_system_fonts=True))
    return compile_anim(ROOT / "tide_legion_td/anim/tlt_elements.zip", "tlt_elements",
                        symbols, animations, atlas_size=256)


if __name__ == "__main__":
    print(build())
