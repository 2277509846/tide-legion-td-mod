"""Compile original Pillow artwork and keyed poses into a DST animation zip.

Each symbol is an RGBA image. Supply animations as {action: {facing: [frame]}}.
Use right, up, left, down (toward the camera), or all. A frame is a list of
(symbol, matrix) or (symbol, matrix, layer) entries in back-to-front order.
The 2x3 matrix maps pixels relative to the original image centre to pixels
relative to the actor's feet, with right and down positive. Both nested rows
and flat (a, b, tx, c, d, ty) matrices are accepted.
"""

from __future__ import annotations

from dataclasses import dataclass
from io import BytesIO
from math import isfinite
from pathlib import Path
from struct import pack
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

from PIL import Image


_FACING = {"right": 1, "up": 2, "left": 4, "down": 8, "all": 255}
_PAD = 4  # A full transparent BC3 block on each side of a symbol.


def _name(text):
    if not isinstance(text, str) or not text or not text.isascii() or "\0" in text:
        raise ValueError(f"Expected a nonempty ASCII name, got {text!r}")
    return pack("<I", len(text)) + text.encode("ascii")


class _Names:
    """Klei uses case-insensitive 32-bit SDBM identifiers and a string table."""

    def __init__(self):
        self.names = {}
        self.ids = {}

    def add(self, text):
        if text not in self.ids:
            _name(text)
            key = 0
            for byte in text.lower().encode("ascii"):
                key = (key * 65599 + byte) & 0xFFFFFFFF
            other = self.names.setdefault(key, text)
            if text.lower() != other.lower():
                raise ValueError(f"Ambiguous DST identifiers {text!r} and {other!r}")
            self.ids[text] = key
        return self.ids[text]

    def encode(self):
        return pack("<I", len(self.names)) + b"".join(
            pack("<I", key) + _name(s) for key, s in sorted(self.names.items())
        )


@dataclass
class _Piece:
    image: Image.Image
    left: float
    top: float
    page: int = 0
    x: int = 0
    y: int = 0

    @classmethod
    def from_image(cls, image):
        rgba = image.convert("RGBA")
        rect = rgba.getchannel("A").getbbox() or (0, 0, 1, 1)
        return cls(rgba.crop(rect), rect[0] - image.width / 2, rect[1] - image.height / 2)


def _power(n):
    return 1 << (n - 1).bit_length()


def _layout(pieces, limit):
    if not isinstance(limit, int) or not 16 <= limit <= 8192 or limit != _power(limit):
        raise ValueError("atlas_size must be a power of two between 16 and 8192")
    # Pack horizontal shelves, aligning each tile to BC3 block boundaries.
    ordered = sorted(pieces.items(), key=lambda p: (-p[1].image.height, -p[1].image.width, p[0]))
    sizes = []
    x = y = row_height = 0
    for symbol, piece in ordered:
        w, h = ((n + 3) // 4 * 4 + 2 * _PAD for n in piece.image.size)
        if max(w, h) > limit:
            raise ValueError(f"{symbol!r} needs {w}x{h} atlas pixels including padding")
        if x + w > limit:
            x, y, row_height = 0, y + row_height, 0
        if not sizes or y + h > limit:
            x = y = row_height = 0
            sizes.append((0, 0))
        piece.page, piece.x, piece.y = len(sizes) - 1, x + _PAD, y + _PAD
        x += w
        row_height = max(row_height, h)
        sizes[-1] = max(sizes[-1][0], x), max(sizes[-1][1], y + h)
    pages = [Image.new("RGBA", (_power(w), _power(h))) for w, h in sizes]
    for piece in pieces.values():
        pages[piece.page].paste(piece.image, (piece.x, piece.y))
    return pages


def _ktex(page):
    # The KTEX atlas starts at the bottom left. Filter premultiplied colour
    # while reducing mip levels to avoid dark or coloured outlines.
    mip = page.transpose(Image.Transpose.FLIP_TOP_BOTTOM).convert("RGBa")
    levels = []
    while True:
        w, h = mip.size
        stream = BytesIO()
        rgba = Image.frombytes("RGBA", mip.size, mip.tobytes())
        rgba.save(stream, "DDS", pixel_format="DXT5")
        dds = stream.getvalue()
        if dds[84:88] != b"DXT5" or len(dds) != 128 + max(4, w) * max(4, h):
            raise RuntimeError("Pillow must support DDS DXT5 encoding")
        levels.append((w, h, dds[128:]))
        if w == h == 1:
            break
        mip = mip.resize((max(1, w // 2), max(1, h // 2)), Image.Resampling.BOX)
    # Native PC, DXT5, 2D, count, default flags and reserved bits.
    flags = 0xFFFC0000 | (len(levels) << 13) | (1 << 9) | (2 << 4)
    header = pack("<4sI", b"KTEX", flags) + b"".join(
        pack("<HHHI", w, h, max(4, w) * 4, len(raw)) for w, h, raw in levels
    )
    return header + b"".join(raw for _, _, raw in levels)


def _build(name, pieces, pages):
    names = _Names()
    for symbol in pieces:
        names.add(symbol)
    if len(names.names) != len(pieces):
        raise ValueError("DST symbol names cannot differ only by case")
    out = bytearray(pack("<4sIII", b"BILD", 6, len(pieces), len(pieces)))
    out += _name(name) + pack("<I", len(pages))
    for i in range(len(pages)):
        out += _name(f"atlas-{i}.tex")
    vertices = bytearray()
    for i, (key, symbol) in enumerate(sorted(names.names.items())):
        p = pieces[symbol]
        w, h = p.image.size
        # Each symbol has one image at index 0 and a rectangular triangle pair.
        out += pack("<4I4f2I", key, 1, 0, 1, p.left + w/2, p.top + h/2, w, h, i*6, 6)
        aw, ah = pages[p.page].size
        for dx, dy in ((0, 0), (w, 0), (0, h), (w, 0), (w, h), (0, h)):
            vertices += pack("<6f", p.left+dx, p.top+dy, 0, (p.x+dx)/aw, 1-(p.y+dy)/ah, p.page)
    return out + pack("<I", len(pieces)*6) + vertices + names.encode()


def _matrix(matrix):
    if len(matrix) == 2:
        (a, b, tx), (c, d, ty) = matrix
    else:
        a, b, tx, c, d, ty = matrix
    values = (a, b, tx, c, d, ty)
    if not all(isfinite(v) for v in values):
        raise ValueError(f"Non-finite transformation {matrix!r}")
    return values


def _frame(frame, pieces, names):
    elements = bytearray()
    left = top = float("inf")
    right = bottom = -left
    # ANIM stores the foremost element first, increasing z toward the back.
    for i, item in enumerate(reversed(frame)):
        if len(item) == 2:
            symbol, matrix = item
            layer = symbol
        else:
            symbol, matrix, layer = item
        p = pieces[symbol]
        a, b, tx, c, d, ty = _matrix(matrix)
        # Compute transformed bounds from the actual trimmed image footprint.
        w, h = p.image.size
        u, v = p.left + w/2, p.top + h/2
        x, y = a*u+b*v+tx, c*u+d*v+ty
        rx, ry = (abs(a)*w+abs(b)*h)/2, (abs(c)*w+abs(d)*h)/2
        left, top = min(left, x-rx), min(top, y-ry)
        right, bottom = max(right, x+rx), max(bottom, y+ry)
        elements += pack("<3I7f", names.add(symbol), 0, names.add(layer),
                         a, c, b, d, tx, ty, -5 + 10*i/len(frame))
    if not frame:
        left = top = right = bottom = 0
    return pack("<4fII", (left+right)/2, (top+bottom)/2, right-left, bottom-top,
                0, len(frame)) + elements


def _animations(name, pieces, animations, fps):
    if not isfinite(fps) or fps <= 0:
        raise ValueError("fps must be a positive finite number")
    names = _Names()
    bank = names.add(name)
    records = bytearray()
    actions = frames = elements = 0
    for action, variants in animations.items():
        if not variants or ("all" in variants and len(variants) > 1):
            raise ValueError(f"{action!r} requires either directional poses or 'all'")
        for facing, sequence in variants.items():
            if facing not in _FACING or not sequence:
                raise ValueError(f"Bad facing or empty animation: {action!r}, {facing!r}")
            records += _name(action) + pack("<BIfI", _FACING[facing], bank, fps, len(sequence))
            actions += 1
            frames += len(sequence)
            for frame in sequence:
                records += _frame(frame, pieces, names)
                elements += len(frame)
    return pack("<4s5I", b"ANIM", 4, elements, frames, 0, actions) + records + names.encode()


def compile_anim(path, name, symbols, animations, *, fps=24, atlas_size=2048):
    """Write a reproducible zip with one shared bank/build name. Return its path.

    atlas_size is the maximum width and height of each power-of-two page.
    One zip can hold actions for every level, pose, and facing of a fighter.
    Requires Pillow with DDS DXT5 encoding support.
    """
    if not symbols or not animations:
        raise ValueError("Provide at least one symbol and animation")
    pieces = {s: _Piece.from_image(im) for s, im in symbols.items()}
    pages = _layout(pieces, atlas_size)
    stream = BytesIO()
    with ZipFile(stream, "w") as archive:
        def write(filename, data):
            archive.writestr(ZipInfo(filename), data, compress_type=ZIP_DEFLATED)
        write("anim.bin", _animations(name, pieces, animations, fps))
        write("build.bin", _build(name, pieces, pages))
        for i, page in enumerate(pages):
            write(f"atlas-{i}.tex", _ktex(page))
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(stream.getvalue())
    return path
