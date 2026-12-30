"""Check troop atlas regions and independently read compiler test swatches."""

import json
import struct
import sys
import tempfile
import unittest
from pathlib import Path
from zipfile import ZipFile

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from dst_anim import compile_anim

ART = Path(__file__).resolve().parents[1] / "art/v2.2.1"


@unittest.skipUnless((ART / "sources").is_dir(), "Optional retired 2.2.1 art archive is absent")
class TroopSheetTest(unittest.TestCase):
    def test_every_opaque_pixel_belongs_to_one_part(self):
        from legion_art import KEYS, PARTS, read_symbol

        regions = json.loads((ART / "regions.json").read_text(encoding="utf8"))
        self.assertEqual(set(regions), set(KEYS))
        for key, pieces in regions.items():
            with self.subTest(unit=key), Image.open(ART / "sources" / (key + ".png")) as sheet:
                self.assertEqual(sheet.mode, "RGBA")
                self.assertEqual(len(pieces), len(PARTS))
                rects = []
                count = 0
                for piece in pieces:
                    for l, t, r, b in ([piece] if isinstance(piece[0], int) else piece):
                        self.assertTrue(0 <= l < r <= sheet.width and 0 <= t < b <= sheet.height)
                        for x, y, u, v in rects:
                            self.assertTrue(r <= x or b <= y or u <= l or v <= t, "overlapping parts")
                        rects.append((l, t, r, b))
                    alpha = read_symbol(sheet, piece).getchannel("A")
                    pixels = sum(alpha.histogram()[128:])
                    self.assertGreater(pixels, 0)
                    count += pixels
                self.assertEqual(count, sum(sheet.getchannel("A").histogram()[128:]))


class Reader:
    def __init__(self, data):
        self.data, self.pos = data, 0

    def read(self, fmt):
        values = struct.unpack_from("<" + fmt, self.data, self.pos)
        self.pos += struct.calcsize("<" + fmt)
        return values[0] if len(values) == 1 else values

    def text(self):
        return self.read(f"{self.read('I')}s").decode("ascii")

    def names(self):
        return {self.read("I"): self.text() for _ in range(self.read("I"))}


class AnimTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.path = Path(temp.name) / "anim" / "tlt_star.zip"
        arm = Image.new("RGBA", (24, 20))
        arm.paste((255, 0, 0, 255), (4, 6, 12, 12))
        arm.paste((0, 0, 255, 255), (4, 12, 12, 18))
        self.images = {
            "arm": arm,
            "blade": Image.new("RGBA", (20, 8), (0, 255, 0, 128)),
            "silk": Image.new("RGB", (8, 8), "white"),
        }
        frame = [("blade", (-1, 0, 2, 0, 1, -14), "back"),
                 ("arm", ((0, -1, 20), (1, 0, -20)), "front")]
        self.face = {"up": 2, "down": 8, "left": 4, "right": 1}
        self.clips = {
            f"idle{lvl}": {face: [frame, frame[1:]] for face in self.face}
            for lvl in (1, 2, 3)
        }
        self.clips["flash"] = {"all": [[("silk", (1, 0, 0, 0, 1, -4))]]}

    def compile(self):
        return compile_anim(self.path, "tlt_star", self.images, self.clips, atlas_size=32)

    def test_clips(self):
        with ZipFile(self.compile()) as z:
            self.assertIsNone(z.testzip())
            a = Reader(z.read("anim.bin"))
        self.assertEqual(a.read("4s5I"), (b"ANIM", 4, 37, 25, 0, 13))
        found = set()
        for _ in range(13):
            action = a.text()
            mask, bank, fps, frames = a.read("BIfI")
            self.assertEqual((bank, fps), (2667863925, 24))
            found.add((action, mask))
            for i in range(frames):
                bounds = a.read("4f")
                self.assertEqual(a.read("I"), 0)
                layers = [a.read("III7f") for _ in range(a.read("I"))]
                if action == "flash":
                    self.assertEqual(bounds, (0, -4, 8, 8))
                    self.assertEqual(layers[0][0:3], (447757493, 0, 447757493))
                    continue
                # A 90-degree rotation about the original centre moves the
                # off-centre visible rectangle to [12,24] x [-28,-20].
                self.assertEqual(bounds, (8, -19, 32, 18) if i == 0 else (18, -24, 12, 8))
                self.assertEqual(layers[0], (808844380, 0, 4283278313, 0, 1, -1, 0, 20, -20, -5))
                if i == 0:
                    self.assertEqual(layers[1], (3515115480, 0, 4290961863, -1, 0, 0, 1, 2, -14, 0))
        self.assertEqual(found, {(k, self.face.get(f, 255)) for k, v in self.clips.items() for f in v})
        self.assertEqual(a.names(), {
            2667863925: "tlt_star", 808844380: "arm", 3515115480: "blade",
            447757493: "silk", 4283278313: "front", 4290961863: "back",
        })
        self.assertEqual(a.pos, len(a.data))

    def read_atlas(self, data):
        t = Reader(data)
        self.assertEqual(t.read("4s"), b"KTEX")
        flags = t.read("I")
        self.assertEqual(flags & ~(31 << 13), 0xFFFC0220)
        sizes = [t.read("HHHI") for _ in range((flags >> 13) & 31)]
        w, h = sizes[0][:2]
        self.assertIn((w, h), ((16, 32), (32, 32)))
        self.assertEqual(len(sizes), 6)
        for i, (width, height, pitch, size) in enumerate(sizes):
            self.assertEqual((width, height), (max(1, w >> i), max(1, h >> i)))
            self.assertEqual(pitch, max(16, width * 4))
            self.assertEqual(size, pitch * max(1, height // 4))
            image = Image.frombytes("RGBA", (width, height), t.read(f"{size}s"), "bcn", (3,))
            if i == 0:
                full = image
        self.assertEqual(t.pos, len(data))
        return full

    def test_build_and_pixels(self):
        with ZipFile(self.compile()) as z:
            b = Reader(z.read("build.bin"))
            self.assertEqual(b.read("4sIII"), (b"BILD", 6, 3, 3))
            self.assertEqual(b.text(), "tlt_star")
            pages = [b.text() for _ in range(b.read("I"))]
            self.assertEqual(pages, ["atlas-0.tex", "atlas-1.tex"])
            decoded = [self.read_atlas(z.read(filename)) for filename in pages]
        records = [b.read("IIIIffffII") for _ in range(3)]
        self.assertEqual([r[0] for r in records], [447757493, 808844380, 3515115480])
        self.assertEqual(records[1][4:8], (-4, 2, 8, 12))
        vertices = [b.read("6f") for _ in range(b.read("I"))]
        self.assertEqual(len(vertices), 18)
        table = b.names()
        self.assertEqual(b.pos, len(b.data))
        for key, n, index, duration, x, y, w, h, start, count in records:
            self.assertEqual((n, index, duration, count), (1, 0, 1, 6))
            vs = vertices[start:start+count]
            self.assertEqual(vs[1], vs[3])
            self.assertEqual(vs[2], vs[5])
            tex = decoded[int(vs[0][5])]
            self.assertEqual(vs[0][:3], (x-w/2, y-h/2, 0))
            self.assertEqual(vs[4][:3], (x+w/2, y+h/2, 0))
            left, top = vs[0][3] * tex.width, vs[0][4] * tex.height
            self.assertEqual((left+w, top-h), (vs[4][3]*tex.width, vs[4][4]*tex.height))
            self.assertEqual(tex.getpixel((int(left)-1, int(top)-1))[3], 0)
            first = tex.getpixel((int(left), int(top)-1))
            last = tex.getpixel((int(left), int(top-h)))
            if table[key] == "arm":
                self.assertEqual(first, (255, 0, 0, 255))
                self.assertEqual(last, (0, 0, 255, 255))
            elif table[key] == "blade":
                self.assertEqual(first[3], 128)
                self.assertAlmostEqual(first[1], 128, delta=4)  # premultiplied
            else:
                self.assertEqual(first, (255, 255, 255, 255))

    def test_reproducible_and_invalid_input(self):
        original = self.compile().read_bytes()
        self.assertEqual(self.compile().read_bytes(), original)
        self.clips["bad"] = {"down": [[("arm", (1, 0, 0, 0, 1, float("nan")))]]}
        with self.assertRaises(ValueError):
            self.compile()
        self.assertEqual(self.path.read_bytes(), original)


if __name__ == "__main__":
    unittest.main()
