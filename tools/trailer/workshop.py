"""Encode additional Workshop previews from the window-only DST recording.

Run python tools/trailer/workshop.py with the same reel A as the gameplay
trailer. The three GIFs in dist/workshop/gameplay are separate from both
the primary Workshop image and the mod payload. This script works offline.
"""
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess

import imageio_ffmpeg
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / ".local/shoot/reelA.mp4"
OUT = ROOT / "dist/workshop/gameplay"

# Frame numbers from the 1728 x 972 recording at 30 fps. Center each crop
# on the action, keeping the placement cards in frame during the build.
SHOTS = [
    ("01-boss", 1197, 66, "1152:648:290:180", 1.0, (416, 10, 64)),
    ("02-formation", 342, 192, "1728:972:0:0", 1.6, (640, 15, 224)),
    ("03-throne", 2061, 69, "1376:774:96:120", 1.0, (416, 10, 64)),
]


def encode(dst, shot, width, fps, colors):
    _, first, frames, crop, speed, _ = shot
    filters = (f"crop={crop},setpts=(PTS-STARTPTS)/{speed},fps={fps},"
               f"scale={width}:-2:flags=bicubic:in_color_matrix=bt709,setsar=1,hqdn3d=2:1.5:4:3,"
               "split[clip][colors];"
               f"[colors]palettegen=max_colors={colors}:stats_mode=full[palette];"
               "[clip][palette]paletteuse=dither=none:diff_mode=rectangle")
    subprocess.run([imageio_ffmpeg.get_ffmpeg_exe(), "-nostdin", "-v", "error",
                    "-y", "-ss", str(first/30), "-t", str(frames/30), "-i", str(SOURCE),
                    "-filter_complex", filters, "-an", "-loop", "0", "-gifflags",
                    "+offsetting+transdiff", str(dst)], check=True)
    return dst.stat().st_size


def main():
    OUT.mkdir(exist_ok=True, parents=True)
    with TemporaryDirectory(dir=OUT) as work:
        for shot in SHOTS:
            tmp = Path(work) / (shot[0] + ".gif")
            # A fixed camera compresses more efficiently than the battle pans.
            for width, fps, colors in [shot[-1], (400, 10, 64), (384, 10, 64)]:
                size = encode(tmp, shot, width, fps, colors)
                print(tmp.name, width, fps, colors, size, flush=True)
                if size < 1_000_000:
                    break
            else:
                raise ValueError(f"{tmp.name} exceeds the Workshop preview budget")
            with Image.open(tmp) as gif:
                assert gif.info["loop"] == 0
                assert abs(gif.n_frames - shot[2] * fps / (30 * shot[4])) <= 1
                for frame in range(gif.n_frames):
                    gif.seek(frame)
                    gif.load()
            tmp.replace(OUT / tmp.name)


if __name__ == "__main__":
    main()
