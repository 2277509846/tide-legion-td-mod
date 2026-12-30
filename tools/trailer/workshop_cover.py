"""Render the square Workshop trailer from the staged in-game boss fight.

Use the same reel as workshop.py. Steam can show a single-frame thumbnail,
so the shield, type and action share the frame throughout the loop.
"""
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess

import imageio_ffmpeg
from PIL import Image, ImageDraw

from graphics import AQUA, WHITE, INK, GOLD, compass, diamond, icon, ocean, text
from workshop import OUT, SOURCE


def title_track(path):
    # Supersample the vector artwork for the small Workshop grid.
    plate = ocean().crop((448, 28, 1472, 1052))
    compass(plate, 512, 570, 417, 0, True)
    d = ImageDraw.Draw(plate)
    edge = [(0, 484), (159, 545), (512, 594), (865, 545), (1024, 484)]
    d.line(edge, INK, width=22)
    d.line(edge, GOLD, width=7)
    d.line([(x,y+16) for x,y in edge], "#ac7d36", width=2)
    for x in (159,865):
        diamond(d,x,545,15,INK)
        diamond(d,x,545,9,GOLD)
    mask = Image.new("L", plate.size, 255)
    ImageDraw.Draw(mask).polygon([(0,0),(1024,0)] + list(reversed([(x,y-9) for x,y in edge])),0)
    plate.putalpha(mask)
    # Draw the shield above the cutout to straddle the footage.
    plate.alpha_composite(icon("crest", 298), dest=(363, 390))
    for label, y, size, face, tint, track in [
        ("TIDE", 765, 179, "serif", WHITE, 7),
        ("LEGION TD", 916, 155, "display", AQUA, 4),
    ]:
        text(plate, label, 512, y+8, size, INK, face, track, 855)
        text(plate, label, 512, y, size, tint, face, track, 855)
    for x, sign in [(194,-1),(830,1)]:
        diamond(d,x,765,13,GOLD)
        d.line((x,765,x+sign*102,765),GOLD,width=3)
    plate.save(path)


def render(track, output, width, fps, duration, colors):
    filters = (
        f"[0:v]fps={fps},crop=1088:680:322:150,scale={width}:{width*5//8}:"
        f"flags=bicubic:in_color_matrix=bt709,hqdn3d=2:1.5:4:3,pad={width}:{width}:0:0,"
        f"setsar=1,format=rgb24[play];"
        f"[1:v]scale={width}:{width}:flags=lanczos,format=rgba[title];"
        "[play][title]overlay=0:0:format=rgb,split[colors][film];"
        f"[colors]palettegen=max_colors={colors}:stats_mode=full[palette];"
        "[film][palette]paletteuse=dither=none:diff_mode=rectangle"
    )
    subprocess.run([imageio_ffmpeg.get_ffmpeg_exe(), "-nostdin", "-y", "-v", "error",
                    "-ss", "39.9", "-t", str(duration), "-i", str(SOURCE), "-i", str(track),
                    "-filter_complex", filters, "-an", "-loop", "0", str(output)], check=True)


def main():
    OUT.parent.mkdir(exist_ok=True, parents=True)
    with TemporaryDirectory(dir=OUT.parent) as temp:
        track = Path(temp) / "title.png"
        cover = Path(temp) / "preview.gif"
        title_track(track)
        for width, fps, seconds, colors in [(448, 10, 2.1, 144), (416, 10, 2.1, 128),
                                            (400, 10, 2, 112), (384, 10, 2, 112)]:
            render(track, cover, width, fps, seconds, colors)
            print(width, fps, seconds, colors, cover.stat().st_size)
            if cover.stat().st_size < 1_000_000:
                break
        else:
            raise ValueError("Cover exceeds Workshop budget")
        with Image.open(cover) as gif:
            assert gif.info["loop"] == 0 and gif.n_frames == round(fps*seconds)
            for i in range(gif.n_frames):
                gif.seek(i)
                gif.load()
        cover.replace(OUT.parent / cover.name)


if __name__ == "__main__":
    main()
