"""Offline package and installation tests. All writes stay in a temporary project."""
import json
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
from xml.etree import ElementTree
from zipfile import ZipFile

import install


class InstallTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.game = self.root / "Fake DST"
        self.mod = self.root / install.MOD.name
        self.dest = self.game / "mods" / self.mod.name
        self.config = self.root / ".local/promotion.json"
        self.config.parent.mkdir()
        (self.root / "tests").mkdir()
        shutil.copy2(install.__file__, self.root / "tests/install.py")
        shutil.copytree(install.MOD, self.mod)
        for name in ("README.md", "README.zh-CN.md", "LICENSE"):
            shutil.copy2(install.ROOT / name, self.root / name)
        self.version = re.search(r'(?m)^version\s*=\s*"([^"]+)"',
                                 (self.mod / "modinfo.lua").read_text(encoding="utf8"))[1]
        paths = patch.multiple(install, ROOT=self.root, MOD=self.mod, GAME=self.game, DEST=self.dest)
        paths.start()
        self.addCleanup(paths.stop)

    def command(self, *args, success=True):
        invocation = [sys.executable, "-B", "-X", "utf8", "tests/install.py", *args]
        result = subprocess.run(invocation, cwd=self.root, env={**os.environ, "DST_GAME": str(self.game)},
                                encoding="utf8", capture_output=True)
        self.assertEqual(result.returncode, 0 if success else 2, result.stdout + result.stderr)

    def package(self, name):
        return self.root / "dist" / f"{self.mod.name}-{self.version}-{name}.zip"

    def read_package(self, name):
        with ZipFile(self.package(name)) as archive:
            self.assertIsNone(archive.testzip())
            self.assertEqual(len(archive.namelist()), len(set(archive.namelist())))
            return {Path(n).relative_to(self.mod.name): archive.read(n) for n in archive.namelist()}

    def test_public_and_local_are_isolated(self):
        self.command("--package-only")
        self.assertFalse(self.game.exists())
        self.assertFalse(self.package("local").exists())
        before = self.package("public").read_bytes()
        self.config.write_text('{"url":"https://shop.example.invalid/"}', encoding="utf8")
        self.command("--local", "--package-only")
        self.assertFalse(self.game.exists())
        self.assertEqual(before, self.package("public").read_bytes())
        public, local = self.read_package("public"), self.read_package("local")
        self.assertEqual(public.keys(), local.keys())
        self.assertEqual([n for n in public if local[n] != public[n]], [install.PROMO])
        self.assertEqual(public[install.PROMO].strip(), b"return false")
        self.assertEqual((self.mod / install.PROMO).read_bytes(), public[install.PROMO])
        self.assertNotIn(b"shop.example.invalid", b"".join(public.values()))
        self.assertEqual(local[install.PROMO],
                         b'return {url="https://shop.example.invalid/", domain="shop.example.invalid"}\n')
        self.assertIn(install.ICON_PACK, public)
        self.assertIn(Path("LICENSE"), public)
        for name in ("README.md", "README.zh-CN.md"):
            text = public[Path(name)].decode("utf8")
            self.assertNotIn("<!-- repo:", text)
            self.assertIn(self.version, text)
            for ref in re.findall(r"\]\(([^)#]+)", text):
                if "://" not in ref:
                    self.assertIn(Path(ref), public)

    def test_mod_list_icon(self):
        self.command("--package-only")
        files = self.read_package("public")
        info = files[Path("modinfo.lua")].decode("utf8")
        def setting(name):
            return re.search(r'(?m)^' + name + r'\s*=\s*"([^"]+)"', info)[1]

        atlas = ElementTree.fromstring(files[Path(setting("icon_atlas"))])
        self.assertEqual(atlas.tag, "Atlas")
        self.assertEqual(atlas.find("Texture").get("filename"), setting("icon"))
        self.assertEqual(atlas.find("Elements/Element").attrib, {
            "name": setting("icon"), "u1": "0", "v1": "0", "u2": "1", "v2": "1",
        })
        tex = files[Path(setting("icon"))]
        magic, flags = struct.unpack_from("<4sI", tex)
        self.assertEqual(magic, b"KTEX")
        self.assertEqual((flags >> 4) & 31, 2)  # BC3
        levels = (flags >> 13) & 31
        self.assertEqual(levels, 9)
        expected = 8 + 10 * levels
        for level in range(levels):
            side = 256 >> level
            block = max(4, side)
            self.assertEqual(struct.unpack_from("<HHHI", tex, 8 + 10 * level),
                             (side, side, 4 * block, block * block))
            expected += block * block
        self.assertEqual(len(tex), expected)

        (self.mod / "modicon.tex").write_bytes(b"not a texture")
        self.command("--package-only", success=False)

    def test_switch_back_to_public(self):
        (self.game / "data/databundles").mkdir(parents=True)
        (self.game / "data/databundles/scripts.zip").touch()
        self.dest.mkdir(parents=True)
        self.config.write_text('{"url":"https://shop.example.invalid"}', encoding="utf8")
        previous = self.root / "art/v2.6.0/tide_legion_td.zip"
        previous.parent.mkdir(parents=True)
        with ZipFile(previous, "w") as archive:
            archive.writestr(self.mod.name + "/README.en.md", b"old guide")
        old = self.dest / "README.en.md"
        old.write_bytes(b"old guide")
        self.command("--local")
        self.assertFalse(old.exists())
        install.verify_runtime()
        for name, content in self.read_package("local").items():
            self.assertEqual((self.dest / name).read_bytes(), content)
        (self.dest / install.PROMO).write_bytes(b"return {}")
        with self.assertRaises(RuntimeError):
            install.verify_runtime()
        old.write_bytes(b"user's own notes")
        self.config.write_bytes(b"bad local settings")
        self.command()
        install.verify_runtime()
        self.assertEqual(old.read_bytes(), b"user's own notes")
        for name, content in self.read_package("public").items():
            self.assertEqual((self.dest / name).read_bytes(), content)

    def test_bad_configuration_fails_before_installation(self):
        for url in (None, "", "http://shop.test/", "https://shop.test/offer",
                    "https://shop.test/?x=123", "https://shop.test/#x", "https://shop.test:123/",
                    "https://other.test@shop.test/", 'https://shop.test/"}', "https://shop.test/\n"):
            with self.subTest(url=url):
                self.config.write_text(json.dumps({"url": url}), encoding="utf8")
                with self.assertRaises(ValueError):
                    install.local_promotion()
        self.command("--local", success=False)
        self.assertFalse(self.game.exists())
        self.assertFalse(self.package("local").exists())
        (self.mod / install.PROMO).write_bytes(b"return {}")
        self.command("--package-only", success=False)
        self.assertFalse(self.package("public").exists())


if __name__ == "__main__":
    unittest.main()
