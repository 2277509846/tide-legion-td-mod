"""Package Tide Legion TD and optionally copy one build to DST_GAME/mods."""
import argparse
from io import BytesIO
import json
import os
from pathlib import Path
import re
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
GAME = Path(os.environ.get("DST_GAME", r"D:\Games\Steam\steamapps\common\Don't Starve Together"))
MOD = ROOT / "tide_legion_td"
DEST = GAME / "mods" / MOD.name
ICON_PACK = Path("anim/tlt_elements.zip")
ASSETS = (ICON_PACK, Path("modicon.xml"), Path("modicon.tex"))
PROMO = Path("scripts/tlt_promotion.lua")
OLD_ART = [Path("anim") / f"tlt_{role}{i:02}.zip"
           for role, n in (("guard", 12), ("send", 6)) for i in range(1, n+1)]
OLD_ART.append(Path("scripts/tlt_art_metrics.lua"))


def local_promotion():
    """Accept one bare HTTPS origin. Only the local build reads this file."""
    path = ROOT / ".local/promotion.json"
    config = json.loads(path.read_text(encoding="utf-8-sig"))
    if not isinstance(config, dict) or set(config) != {"url"} or not isinstance(config["url"], str):
        raise ValueError("Expected a single url string in .local/promotion.json")
    # Restrict the generated Lua strings to DNS names, with no credentials,
    # extra path, query, fragment, port, escapes or code from a config file.
    label = r"[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?"
    match = re.fullmatch(rf"https://((?:{label}\.)+[a-z]{{2,63}})/?", config["url"], re.I | re.ASCII)
    if not match or len(match[1]) > 253:
        raise ValueError("Expected an HTTPS website root in .local/promotion.json")
    domain = match[1].lower()
    return f'return {{url="https://{domain}/", domain="{domain}"}}\n'.encode("ascii")


def player_guide(path):
    """Omit source-tree-only sections of the guide in the installed version."""
    guide, skip = [], False
    for line in path.read_text(encoding="utf-8-sig").splitlines(keepends=True):
        marker = line.strip()
        if marker in ("<!-- repo:start -->", "<!-- repo:end -->"):
            if skip == (marker == "<!-- repo:start -->"):
                raise ValueError(f"Unmatched repository section in {path}")
            skip = not skip
        elif not skip:
            guide.append(line)
    if skip:
        raise ValueError(f"Unclosed repository section in {path}")
    return "".join(guide).encode("utf-8")


def public_files():
    if any((MOD / name).exists() for name in OLD_ART):
        raise RuntimeError("Unexpected custom troop files in the native-model release")
    with zipfile.ZipFile(MOD / ICON_PACK) as src:
        if src.testzip() or set(src.namelist()) != {"build.bin", "anim.bin", "atlas-0.tex"}:
            raise RuntimeError("Invalid element icons. Run tools/element_icons.py to rebuild.")
    files = {p.relative_to(MOD): p.read_bytes() for p in MOD.rglob("*.lua") if p.is_file()}
    if files.get(PROMO, b"").strip() != b"return false":
        raise ValueError(f"Expected a disabled public module at {PROMO}")
    for asset in ASSETS:
        files[asset] = (MOD / asset).read_bytes()
    if not files[Path("modicon.tex")].startswith(b"KTEX"):
        raise ValueError("Invalid mod icon. Run tools/mod_icon.py to rebuild.")
    files[Path("LICENSE")] = (ROOT / "LICENSE").read_bytes()
    for name in ("README.md", "README.zh-CN.md"):
        files[Path(name)] = player_guide(ROOT / name)
    return files


def verify_runtime():
    """Require the installed gameplay scripts and a known build's client config."""
    for src in [*MOD.rglob("*.lua"), *(MOD / asset for asset in ASSETS)]:
        relative = src.relative_to(MOD)
        actual = (DEST / relative).read_bytes()
        if actual != src.read_bytes() and (relative != PROMO or actual != local_promotion()):
            raise RuntimeError(f"Run tests/install.py to update {relative}")


def write_verified(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.is_file() and path.read_bytes() == data:
        return
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as temp:
        tmp = Path(temp.name)
        try:
            temp.write(data)
            temp.close()
            tmp.replace(path)
        finally:
            tmp.unlink(missing_ok=True)
    if path.read_bytes() != data:
        raise OSError(f"Could not verify {path}")


def package(files, build):
    info = files[Path("modinfo.lua")].decode("utf-8-sig")
    version = re.search(r'(?m)^version\s*=\s*"(\d+\.\d+\.\d+)"', info)
    if not version:
        raise ValueError("Expected a three-part mod version in modinfo.lua")
    path = ROOT / "dist" / f"{MOD.name}-{version[1]}-{build}.zip"
    contents = {(Path(MOD.name) / p).as_posix(): files[p] for p in sorted(files)}
    buffer = BytesIO()
    with zipfile.ZipFile(buffer, "w") as archive:
        for name, data in contents.items():
            # A fixed timestamp keeps repeated builds byte-identical.
            entry = zipfile.ZipInfo(name)
            entry.create_system = 3
            entry.external_attr = 0o100644 << 16
            archive.writestr(entry, data, compress_type=zipfile.ZIP_DEFLATED)
    with zipfile.ZipFile(buffer) as archive:
        if archive.namelist() != list(contents) or any(archive.read(k) != v for k, v in contents.items()):
            raise RuntimeError(f"ZIP verification failed for {path}")
    write_verified(path, buffer.getvalue())
    print(f"Built and verified {path}")


def remove_obsolete(version, paths):
    """Only retire exact copies of obsolete files from a known local backup."""
    backup = ROOT / "art" / version / "tide_legion_td.zip"
    if not backup.is_file():
        return
    with zipfile.ZipFile(backup) as previous:
        for relative in paths:
            dst = DEST / relative
            if dst.is_symlink() or dst.resolve() != DEST.resolve() / relative or not dst.is_file():
                continue
            name = (Path(MOD.name) / relative).as_posix()
            if name in previous.namelist() and dst.read_bytes() == previous.read(name):
                dst.unlink()
            else:
                print(f"Preserved locally modified file: {dst}")


def install(local=False, package_only=False):
    files = public_files()
    config = local_promotion() if local else None
    package(files, "public")
    if local:
        files[PROMO] = config
        package(files, "local")
    if package_only:
        return
    if not (GAME / "data/databundles/scripts.zip").is_file() or not (GAME / "mods").is_dir():
        raise RuntimeError(f"DST_GAME must point to an installed DST directory: {GAME}")
    if DEST.resolve() != (GAME / "mods").resolve() / MOD.name:
        raise RuntimeError("Unexpected installation target")
    for relative in files:
        if (DEST / relative).resolve() != DEST.resolve() / relative:
            raise RuntimeError(f"Unexpected path {DEST / relative}")
    for relative, data in files.items():
        write_verified(DEST / relative, data)
    remove_obsolete("v2.2.1", OLD_ART)
    remove_obsolete("v2.6.0", [Path("README.en.md")])
    print(f"Installed and verified {len(files)} files ({'local' if local else 'public'}) in {DEST}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--local", action="store_true",
                        help="also build and select the private version using .local/promotion.json")
    parser.add_argument("--package-only", action="store_true", help="skip installation (no DST needed)")
    args = parser.parse_args()
    try:
        install(local=args.local, package_only=args.package_only)
    except (OSError, RuntimeError, ValueError, zipfile.BadZipFile) as exc:
        parser.error(str(exc))
