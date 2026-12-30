"""Edit local client recordings and the seed 17 tactical sequences together."""
from functools import lru_cache
from pathlib import Path
import subprocess

import imageio_ffmpeg
import numpy as np
from PIL import Image, ImageDraw

from graphics import (AQUA, GOLD, H, INK, WHITE, W, diamond, ease, ocean,
                      impact, put, symbol, text)
from scenes import footer, scene


# Cut in frames at 30 fps. Reels A/B/C are window-only captures from the mod.
# Source in-points are measured from the first encoded frame, including preroll.
FPS = 30
SHOTS = {
    0:    ("B", 1452),  # Wave 13, leaked column
    99:   ("B", 228),   # The king
    300:  ("A", 74),    # Portal
    540:  ("C", 186),   # AI formations
    690:  ("A", 328),   # Barracks, buys on A frames 363, 430 and 497
    900:  ("B", 362),   # Wave 1 approach
    975:  ("A", 908),   # First clash
    1410: ("A", 618),   # Outpost, send on frame 683
    1710: ("A", 2355),  # Wave 20
    1791: ("B", 833),   # Boss close-up
    1890: ("A", 1570),  # Support
}
SECTIONS = (0, 6, 10, 13, 18, 23, 30, 35, 39, 43, 47, 52, 57, 63, 70, 79, 85)
# Enter and leave tactical graphics with a short diagonal wipe. Stay on the
# live action across a camera cut, including the mid-fight HUD switch.
TO_GRAPHICS = (6, 13, 35, 52, 70)
TO_GAME = (10, 18, 47, 57)


def decode(reels, reel, offset, count):
    path = Path(reels) / f"reel{reel}.mp4"
    if not path.is_file():
        raise FileNotFoundError(path)
    cmd = [imageio_ffmpeg.get_ffmpeg_exe(), "-nostdin", "-v", "error", "-xerror",
           "-threads", "2", "-ss", f"{offset/FPS:.8f}", "-i", str(path),
           "-an", "-sn", "-filter_threads", "2", "-vf",
           "fps=30,scale=1920:1080:flags=lanczos:in_color_matrix=bt709,format=rgb24",
           "-frames:v", str(count), "-f", "rawvideo", "-threads", "1", "pipe:1"]
    with subprocess.Popen(cmd, stdout=subprocess.PIPE) as reader:
        with reader.stdout as stream:
            for i in range(count):
                data = stream.read(W * H * 3)
                if len(data) != W * H * 3:
                    raise ValueError(f"{path} ended before frame {offset + i}")
                yield Image.frombytes("RGB", (W, H), data)
        if reader.wait():
            raise subprocess.CalledProcessError(reader.returncode, cmd)


@lru_cache(maxsize=6)
def scrim(width, height):
    # A soft edge leaves the playfield and the actual game controls visible.
    y, x = np.mgrid[-1:1:complex(height), 0:1:complex(width)]
    a = np.clip((1 - x) * 2.65, 0, 1) * np.clip((1 - np.abs(y)) * 1.85, 0, 1)
    im = Image.new("RGBA", (width, height), INK)
    im.putalpha(Image.fromarray((a*a*(3-2*a)*217).astype("uint8")))
    return im


def caption(im, t, start, label, title, *, small=False, top=False):
    if small:
        width, height, x, y, size, limit = 655, 324, 67, 718, 64, 404
    else:
        width, height, x, y, size, limit = 1220, 462, 96, 877, 84, 860
    if top:
        y = 158
    put(im, scrim(width, height), 0, y, "left")
    shift = round(36 * (1 - ease((t - start) / .23)))
    d = ImageDraw.Draw(im)
    d.line((x + 6, y - 50, x + 61, y - 50), GOLD, 3)
    diamond(d, x + 6, y - 50, 5, GOLD)
    text(im, "IN-GAME   /   " + label, x + 72, y - 50,
         22 if small else 26, GOLD, "mono", 2, limit - 68, "left")
    text(im, title, x - shift, y + 25, size, WHITE, "display", 1, limit, "left")


def annotate(im, t):
    if t < 3.3:
        caption(im, t, 0, "WAVE 13   ·   BOTH TEAMS", "66 ENEMIES GOT THROUGH")
    elif t < 6:
        caption(im, t, 3.3, "WAVE 13", "CAN THE THRONE HOLD?", top=True)
    elif t < 13:
        caption(im, t, 10, "BY THE SPAWN PORTAL", "ENTER TIDE ISLAND")
    elif t < 23:
        caption(im, t, 18, "1–4 PLAYERS", "AI FILLS THE OPEN LANES")
    elif t < 30:
        # Match the three purchases to the visible card and the target square.
        units = ((24.17, 726, 1027, 384, "OX GUARD"),
                 (26.40, 954, 894, 405, "MANTIS"),
                 (28.63, 1066, 1032, 544, "FROST MAGE"))
        start, name = 23, "OX GUARD"
        for when, card, x, y, unit in units:
            if t >= when - .47 and name != unit:
                start, name = when - .47, unit
            age = t - when
            if -.46 <= age < .26:
                ImageDraw.Draw(im).rounded_rectangle(
                    (card-46, 919, card+46, 1022), 5, outline=GOLD, width=4)
            impact(im, x, y, age/.58, 94, AQUA)
        caption(im, t, start, "6 × 5 GRID", name, small=True)
    elif t < 32.5:
        caption(im, t, 30, "WAVE 01", "PROTECT YOUR BACK LINE", top=True)
    elif t < 35:
        caption(im, t, 32.5, "WAVE 01", "GUARDS FIGHT ON THEIR OWN")
    elif t < 52:
        if t < 49.17:
            caption(im, t, 47, "TIDE SCOUT", "SEND FOR 20 WOOD", small=True)
            ImageDraw.Draw(im).rounded_rectangle((603, 923, 709, 1059), 6, outline=GOLD, width=4)
        else:
            caption(im, t, 49.17, "INCOME", "+2 GOLD PER WAVE", small=True)
            impact(im, 226, 44, (t - 49.17) / .63, 64, GOLD)
    elif t < 63:
        caption(im, t, 57, "WAVE 20   ·   BOSS", "HOLD THE LINE")
    elif t < 67.4:
        caption(im, t, 63, "LANE 01", "REINFORCE YOUR ALLIES")
    else:
        caption(im, t, 67.4, "LANE 01", "13 CROSS-LANE KILLS")


def graphic(t):
    im = scene(t)
    if 13 <= t < 79:
        footer(im, t, "TIDE LEGION TD    /    1–4 PLAYERS")
    if t > 84.38:
        im = Image.blend(im, Image.new("RGB", im.size, INK), ease((t-84.38)/.64))
    return im


def wipe(before, after, u):
    x = round((W + 430) * u) - 45
    mask = Image.new("L", before.size)
    ImageDraw.Draw(mask).polygon([(0, 0), (x, 0), (x-335, H), (0, H)], 255)
    im = Image.composite(after, before, mask)
    draw = ImageDraw.Draw(im)
    for dx, width, c in ((-23, 5, AQUA), (-18, 27, INK), (9, 4, GOLD)):
        a = x + dx
        draw.polygon([(a, 0), (a+width, 0), (a+width-335, H), (a-335, H)], c)
    return im


def frames(reels, start, end):
    lo, hi = start*FPS, end*FPS
    if lo not in SHOTS:
        for i in range(lo, hi):
            yield graphic(i / FPS)
        return
    before = graphic((lo-1)/FPS) if start in TO_GAME else None
    after = graphic(end) if end in TO_GRAPHICS else None
    cuts = sorted(n for n in SHOTS if lo <= n < hi) + [hi]
    for a, b in zip(cuts, cuts[1:]):
        reel, offset = SHOTS[a]
        for i, im in enumerate(decode(reels, reel, offset, b-a), a):
            annotate(im, i / FPS)
            if before and i-lo < 8:
                im = wipe(before, im, (i-lo+1)/9)
            elif after and hi-i <= 8:
                im = wipe(im, after, (9-hi+i)/9)
            yield im


def thumbnail(reels, path):
    still, = decode(reels, "B", 283, 1)
    im = ocean().copy()
    im.paste(still, (184, 0))
    alpha = np.clip((np.arange(W)-527)/480, 0, 1)
    mask = Image.fromarray((255 * (1 - alpha*alpha*(3 - 2*alpha))).astype("uint8")[None,:])
    im.paste(ocean(), (0, 0), mask.resize(im.size))
    symbol(im, "crest", 438, 198, 292)
    text(im, "TIDE", 436, 465, 221, WHITE, "serif", 2, 716)
    text(im, "LEGION TD", 443, 682, 179, AQUA, "display", 2, 733)
    text(im, "DON'T STARVE TOGETHER", 444, 883, 51, GOLD, "display", 5, 738)
    text(im, "CO-OP TOWER DEFENSE MOD", 444, 963, 30, WHITE, "mono", 5, 730)
    im.resize((1280, 720), Image.Resampling.LANCZOS).save(path, quality=95, subsampling=0)
