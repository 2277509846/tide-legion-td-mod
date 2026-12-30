"""Render the tactical trailer or combine it with local gameplay footage."""
import argparse
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path
import shutil
import subprocess
import tempfile

import imageio_ffmpeg
from PIL import Image

from capture import ROOT, TRACE, capture
from graphics import AQUA, GOLD, WHITE, compass, flash, flotsam, ocean, symbol, text
from mix import SECONDS, soundtrack
from scenes import frame
import gameplay

HERE = Path(__file__).resolve().parent
OUT = ROOT / "dist/trailers"
AUDIO = ROOT / ".local/audio"
FPS = 30
FILM = "Tide-Legion-TD"
SECTIONS = (0, 6, 13, 23, 35, 47, 57, 63, 70, 79, SECONDS)


def artwork(out):
    im = ocean("right").copy()
    compass(im, 1430, 529, 517, 3, True)
    flash(im, 1430, 520, 1136, "#129c99")
    flotsam(im, 2)
    symbol(im, "crest", 1430, 535, 766)
    text(im, "DON'T STARVE TOGETHER MOD", 541, 219, 44, GOLD, "mono", 4, 916)
    text(im, "TIDE", 541, 417, 233, WHITE, "serif", 3, 860)
    text(im, "LEGION TD", 541, 633, 178, AQUA, "display", 2, 900)
    text(im, "4 LANES. ONE THRONE.", 541, 816, 73, GOLD, "display", 4, 890)
    im.resize((1280,720), Image.Resampling.LANCZOS).save(out / "thumbnail.jpg", quality=96, subsampling=0)
    dst = ROOT / "media/tactical-preview.png"
    dst.parent.mkdir(exist_ok=True)
    frame(18).resize((1280,720), Image.Resampling.LANCZOS).save(dst)


def ffmpeg():
    return [imageio_ffmpeg.get_ffmpeg_exe(), "-hide_banner", "-loglevel", "error", "-y"]


def section(job):
    path, start, end, reels = job
    cmd = ffmpeg()+[
        "-f","rawvideo","-pixel_format","rgb24","-video_size","1920x1080",
        "-framerate",str(FPS),"-i","pipe:0","-an","-filter_threads","1",
        "-vf","scale=out_color_matrix=bt709:out_range=tv,format=yuv420p",
        "-c:v","libx264","-preset","veryfast","-crf","16","-threads","2",
        "-profile:v","high","-g","15","-bf","2","-colorspace","bt709",
        "-color_primaries","bt709","-color_trc","bt709",
        "-x264-params","colorprim=bt709:transfer=bt709:colormatrix=bt709",str(path)]
    with subprocess.Popen(cmd, stdin=subprocess.PIPE) as proc:
        with proc.stdin as pipe:
            frames = (gameplay.frames(reels, start, end) if reels else
                      (frame(i/FPS) for i in range(start*FPS, end*FPS)))
            for im in frames:
                pipe.write(im.tobytes())
        if proc.wait():
            raise subprocess.CalledProcessError(proc.returncode, cmd)
    print(f"Finished {start:02d}–{end:02d} s", flush=True)
    return path


def movie(args, work, out):
    if not args.silent:
        soundtrack(work / "mix.wav", args.score, args.effects, args.burst)
    cuts = gameplay.SECTIONS if args.gameplay else SECTIONS
    jobs = [(work/f"part{a}.mp4", a, b, args.gameplay) for a,b in zip(cuts, cuts[1:])]
    with ProcessPoolExecutor(max_workers=args.workers) as pool:
        parts = list(pool.map(section, jobs))
    manifest = work / "concat.txt"
    manifest.write_text("".join(f"file '{p.name}'\n" for p in parts), encoding="ascii")
    cmd = ffmpeg() + ["-f","concat","-safe","1","-i",str(manifest)]
    if not args.silent:
        cmd += ["-i",str(work/"mix.wav"),"-map","0:v","-map","1:a",
                "-c:a","aac","-b:a","384k","-ar","48000","-ac","2"]
    title = "Gameplay and tactics" if args.gameplay else "Tactical simulation"
    cmd += ["-metadata",f"title=Tide Legion TD | {title}",
            "-c:v","copy","-movflags","+faststart","-t",str(SECONDS),str(work/"master.mp4")]
    subprocess.run(cmd, check=True)
    name = FILM + ("-Gameplay" if args.gameplay else "") + ("-silent" if args.silent else "")
    (work/"master.mp4").replace(out / (name + ".mp4"))


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--reuse", action="store_true", help="reuse the local seed 17 capture")
    p.add_argument("--stills", action="store_true", help="prepare the thumbnail and captions without encoding the movie")
    p.add_argument("--silent", action="store_true", help="build a silent movie without audio inputs")
    p.add_argument("--workers", type=int, default=3)
    p.add_argument("--gameplay", type=Path, metavar="REELS",
                   help="mix the three local client reels with tactical sequences")
    for key, name in (("score","tidescore"), ("effects","tidefx"), ("burst","tideburst")):
        p.add_argument("--"+key, type=Path, default=AUDIO / (name+".wav"))
    args = p.parse_args()
    if not args.reuse or not TRACE.exists():
        capture()
    edition = "gameplay" if args.gameplay else ""
    out = OUT / edition
    out.mkdir(parents=True, exist_ok=True)
    if args.gameplay:
        gameplay.thumbnail(args.gameplay, out / "thumbnail.jpg")
    else:
        artwork(out)
    shutil.copyfile(HERE / edition / "trailer.en.srt", out / "trailer.en.srt")
    if not args.stills:
        with tempfile.TemporaryDirectory(dir=out) as folder:
            movie(args, Path(folder), out)
    print("Output", out)


if __name__ == "__main__":
    main()
