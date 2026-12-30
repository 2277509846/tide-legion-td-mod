"""Compile the project's wave shield into DST's menu texture."""
from pathlib import Path

from PIL import Image

from dst_anim import _ktex
from trailer.graphics import compass, ocean, symbol

ROOT = Path(__file__).resolve().parents[1]


def render():
    # Keep the lettering on the Workshop cover. At list size the crest alone
    # is more legible, with room for the game's own border.
    frame = ocean().crop((448, 28, 1472, 1052))
    compass(frame, 512, 512, 430, 0, True)
    symbol(frame, "crest", 512, 512, 906)
    return frame.resize((256, 256), Image.Resampling.LANCZOS).convert("RGBA")


if __name__ == "__main__":
    icon = render()
    (ROOT / "tide_legion_td/modicon.tex").write_bytes(_ktex(icon))
    output = ROOT / "dist/workshop"
    output.mkdir(exist_ok=True, parents=True)
    icon.save(output / "modicon.png")
