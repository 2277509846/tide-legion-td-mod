"""Nautical chart, heraldry and typography for the tactical film."""
from functools import lru_cache
from io import BytesIO
from math import cos, sin, pi, tau, exp
from pathlib import Path
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from resvg_py import svg_to_bytes

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
W, H = 1920, 1080
INK = "#051522"
AQUA = "#61efda"
GOLD = "#ffca64"
RED = "#ff765b"
WHITE = "#fff3d6"
MIST = "#a6c7c8"
COLORS = [WHITE, "#46baff", "#ff803d", "#98f3fe", "#c995ff"]
ELEMENTS = ["", "water", "fire", "ice", "thunder"]


def clamp(n):
    return max(0, min(1, n))


def ease(n):
    n = clamp(n)
    return n*n*(3-2*n)


def pop(n):
    return 1-(1-clamp(n))**3 + .1*sin(pi*clamp(n))


def mix(a, b, v):
    return a + v*(b-a)


def polar(x, y, r, a):
    return round(x+r*cos(a)), round(y+r*sin(a))


def ring(x, y, r):
    return (round(x-r), round(y-r), round(x+r), round(y+r))


@lru_cache(maxsize=96)
def font(size, face):
    paths = {
        "display": ("impact.ttf", "DejaVuSansCondensed-Bold.ttf"),
        "serif": ("georgiab.ttf", "DejaVuSerif-Bold.ttf"),
        "body": ("arialbd.ttf", "DejaVuSans-Bold.ttf"),
        "mono": ("consolab.ttf", "DejaVuSansMono-Bold.ttf"),
    }
    for name in paths[face]:
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            pass
    raise OSError(f"Install a font for {face}: {paths[face]}")


@lru_cache(maxsize=230)
def letterpress(text, size, color, face, track, limit):
    f = font(size, face)
    left, top, right, bottom = f.getbbox(text)
    width = right-left + (len(text)-1)*track
    dst = Image.new("RGBA", (width+12, bottom-top+12))
    draw = ImageDraw.Draw(dst)
    x = 6-left
    for part in text if track else (text,):
        draw.text((x, 6-top), part, color, font=f)
        x += f.getlength(part) + track
    if limit and dst.width > limit:
        dst = dst.resize((limit, dst.height), Image.Resampling.LANCZOS)
    return dst


def put(frame, layer, x, y, anchor="center"):
    x = round(x-layer.width*{"left": 0, "center": .5, "right": 1}[anchor])
    frame.paste(layer, (x, round(y-layer.height/2)), layer)


def text(frame, s, x, y, size=36, color=WHITE, face="body", track=0, limit=None, anchor="center"):
    put(frame, letterpress(str(s), size, color, face, track, limit), x, y, anchor)


def diamond(draw, x, y, r, col):
    draw.polygon([(x-r,y),(x,y-r),(x+r,y),(x,y+r)], col)


# All symbols are purpose-drawn silhouettes. SVGs can be rendered at any scale.
PATHS = {
    "shield": "M50 6L89 19 84 59Q76 81 50 95Q24 81 16 59L11 19ZM50 20V81Q68 70 72 55L76 29Z",
    "swords": "M11 5L27 10 76 61 84 53 91 60 81 70 95 84 85 94 71 80 61 90 54 83 63 74 11 23ZM89 5L90 23 65 48 53 36 74 12ZM24 61L37 49 49 61 37 74 46 83 39 90 29 80 15 94 5 84 19 70 9 60 16 53Z",
    "star": "M50 1L59 34 86 14 66 41 99 50 66 59 86 86 59 66 50 99 41 66 14 86 34 59 1 50 34 41 14 14 41 34Z",
    "arrow": "M7 47H62V27L95 51 62 76V56H7ZM28 15L45 9 59 14V24L44 19ZM28 85L45 91 59 86V76L44 81Z",
    "helmet": "M8 10L30 23 50 9 70 23 92 10 83 44 86 68 61 88V60L76 54V43L54 51V95H46V51L24 43V54L39 60V88L14 68 17 44Z",
    "boss": "M2 6L21 29 40 27 50 5 60 27 79 29 98 6 91 46 80 55 77 77 57 92 63 70 56 64 50 97 44 64 37 70 43 92 23 77 20 55 9 46ZM22 42L29 57 45 59 40 50ZM78 42L71 57 55 59 60 50Z",
    "crown": "M4 20L29 43 50 8 71 43 96 20 82 72 18 72ZM20 79H80V90H20ZM50 42L43 53 50 63 57 53Z",
    "axe": "M12 80L69 12 80 21 23 91ZM46 23Q22 22 11 32Q22 57 34 60L56 31ZM69 38L81 26Q89 40 93 44L80 55Z",
    "coin": "M50 2A48 48 0 1 0 50.01 2ZM50 12A38 38 0 1 0 50.01 12ZM50 18A32 32 0 1 0 50.01 18ZM50 28L34 50 50 72 66 50Z",
    "wing": "M95 12L78 39H58L65 45H81L65 63H46L53 70H63L41 90 6 82 32 63 45 34Z",
    "gem": "M5 35L28 10H72L95 35 50 94ZM21 39L44 73 34 39ZM28 30H36L43 17ZM50 19L42 30H58ZM58 39H42L50 74ZM57 17L64 30H72ZM66 39L56 73 79 39Z"
}


@lru_cache(maxsize=64)
def master(name, color):
    if name in ELEMENTS[1:] or name == "crest":
        path = HERE/"crest.svg" if name == "crest" else ROOT/"art/elements"/(name+".svg")
        src = path.read_text(encoding="utf8")
    else:
        src = f'<svg xmlns="http://www.w3.org/2000/svg" width="100" height="100" viewBox="0 0 100 100"><path fill="{color}" fill-rule="evenodd" d="{PATHS[name]}"/></svg>'
    n = 840 if name == "crest" else 320
    return Image.open(BytesIO(svg_to_bytes(svg_string=src, width=n, height=n))).convert("RGBA")


@lru_cache(maxsize=360)
def icon(name, size, color=WHITE):
    return master(name, color).resize((size, size), Image.Resampling.LANCZOS)


def symbol(frame, name, x, y, size, color=WHITE):
    if size >= 2:
        put(frame, icon(name, round(size), color), x, y)


@lru_cache(maxsize=64)
def halo(size, color):
    rgb = bytes.fromhex(color[1:])
    z = np.linspace(-1,1,160)
    field = np.maximum(0, 1 - np.hypot(z[None,:], z[:,None]))**2
    im = Image.new("RGBA", (160,160), tuple(rgb))
    im.putalpha(Image.fromarray((field*155).astype("uint8")))
    return im.resize((size, size), Image.Resampling.BILINEAR)


def flash(frame, x, y, size, color):
    if size > 2:
        put(frame, halo(max(8, round(size/8)*8), color), x, y)


@lru_cache(maxsize=3)
def ocean(style="wide"):
    y,x = np.mgrid[0:H,0:W].astype("float32")
    r = np.hypot((x-(W*.68 if style=="right" else W*.5))/1040, (y-495)/715)
    fog = np.maximum(0,1-r)**1.45
    grain = np.random.default_rng(73).normal(size=(H,W)).astype("float32") * 1.55
    wave = np.sin(y*.076 + 1.9*np.sin(.014*x+.004*y) + 2*np.cos(.006*x-.011*y))
    glow = np.array([12,69,78] if style!="red" else [91,23,27],dtype="float32")
    b = np.array([5,18,32])+fog[:,:,None]*glow
    b += (grain+np.maximum(0,wave-.967)*200)[:,:,None]
    frame = Image.fromarray(np.clip(b,0,255).astype("uint8"))
    d = ImageDraw.Draw(frame, "RGBA")
    for i in range(0,1921,120):
        d.line((i,0,i,H), (84,200,194,12))
    for i in range(60,H,120):
        d.line((0,i,W,i), (84,200,194,12))
    for i in range(-8,10):
        d.line((960,540,960+1400*cos(i*pi/8),540+1400*sin(i*pi/8)), (111,220,207,14))
    return frame


def flotsam(im, t):
    d = ImageDraw.Draw(im, "RGBA")
    for i in range(79):
        x,y = (i*371+8*t)%W, (121*i-16*t-19*sin(1.1*t+i))%H
        v = .5+.5*sin(i*6.91+t*1.8)
        r = 1+v*3
        diamond(d,x,y,r,(255,215,139,int(140*v)))


def compass(im, x, y, r, t, strong=False):
    d = ImageDraw.Draw(im, "RGBA")
    ink = (246,203,118,116 if strong else 50)
    for scale in (.69,.73,.89,.91,1):
        d.ellipse(ring(x,y,r*scale),outline=ink,width=2)
    for k in range(128):
        a=t*.034+k*tau/128
        d.line([polar(x,y,r*(.76 if k%8==0 else .84),a),polar(x,y,r*.887,a)],ink,3 if k%8==0 else 1)
        if k%16==0:
            p = polar(x,y,r*1.11,a)
            l,h = [polar(x,y,r*.49,a+sign*.085) for sign in (-1,1)]
            d.polygon([p,l,(x,y)], ink)
            d.line([p,h,(x,y)],ink,2)
        if k%8==0:
            diamond(d,*polar(x,y,r*.995,a),7,ink)


def impact(im,x,y,t,r,col):
    if not 0<=t<1:
        return
    d=ImageDraw.Draw(im,"RGBA")
    c=tuple(bytes.fromhex(col[1:]))+(int(248*(1-t)),)
    radius=r*(1-(1-t)**3)
    d.ellipse(ring(x,y,radius),outline=c,width=max(1,int((1-t)*6)))
    for j in range(18):
        a = j*2.4
        f = .85+.28*sin(j*3.2)
        d.line([polar(x,y,radius*f,a),polar(x,y,radius*f*(1.22-t*.22),a)], c, 3)
    if t<.46:
        flash(im,x,y,r*2*(1-t/.46),col)


def coastline(tiles):
    # Trace the same ocean boundary as world generation, then soften corners.
    edges={}
    for x,z,_ in tiles:
        points=[(-z-2,x-2),(-z+2,x-2),(-z+2,x+2),(-z-2,x+2)]
        for a,b in zip(points,points[1:]+points[:1]):
            if edges.pop((b,a),None) is None:
                edges[a,b]=1
    follow=dict(edges.keys())
    p=next(iter(follow))
    border=[]
    while p in follow:
        border.append(p)
        p=follow.pop(p)
    rng=random.Random(251)
    return [(x+rng.uniform(-1.3,1.3),y+rng.uniform(-1.3,1.3)) for x,y in border]


def island(d, border, X, Y, scale):
    for s, col, dy in [(1.085,"#0a3647",0),(1.055,"#15515b",0),(1.034,"#238284",0),
                       (1.016,"#70ccc0",0),(1,"#092b35",9),(1,"#deab66",0),
                       (.984,"#16434b",0),(.945,"#10303c",0)]:
        d.polygon([(X+x*scale*s,Y+y*scale*s+dy) for x,y in border],col)
    for i in range(96):
        a=i*2.41
        x,y=polar(X,Y,scale*(53+10*sin(i*1.51)),a)
        if abs(x-X)<9*scale or abs(y-Y)<12*scale or abs(x-X)>51*scale:
            continue
        # Small cartographer's reef symbols and sea grass
        r=scale*(.3+.35*(i%4))
        d.polygon([(x-r,y+r),(x-r*.25,y-r),(x+r,y+r)], "#20515a")
        d.line([(x-r,y+r),(x-r*.25,y-r),(x+r*.45,y)],"#34747a",max(1,round(scale*.18)))


@lru_cache(maxsize=2)
def shade(left):
    x = np.linspace(0,1,W)
    f = np.clip((x-.225)/.39,0,1)
    alpha = np.maximum((1-f*f*(3-2*f))*.985 if left else 0,
                       .68*np.maximum(0,(np.abs(np.linspace(-1,1,H))[:,None]-.76)/.24))
    im = Image.new("RGBA",(W,H),INK)
    im.putalpha(Image.fromarray(np.broadcast_to((alpha*255).astype("uint8"),(H,W))))
    return im
