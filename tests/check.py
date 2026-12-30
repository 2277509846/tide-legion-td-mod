"""Lua 5.1 syntax, gameplay, RPC, asset and client tests with installed DST data."""
from pathlib import Path
from zipfile import ZipFile
import os
import re
import struct
import subprocess
import sys
from install import ROOT, GAME, MOD, OLD_ART, ICON_PACK

sys.path.insert(0, str(ROOT / ".test_tools"))
from lupa.lua51 import LuaRuntime

os.chdir(ROOT)
lua = LuaRuntime()
for src in sorted(MOD.rglob("*.lua")) + sorted((ROOT / "tests").glob("*.lua")):
    lua.compile(src.read_text(encoding="utf8"), name=src.name)
print("Lua 5.1 syntax passed", flush=True)

# Inspect native dependencies through the same Asset / Prefab calls DST runs.
lua.globals().package.path = (MOD / "scripts/?.lua").as_posix()
declared = lua.execute("""
function Asset(kind,path) assert(kind=="ANIM") return path end
function Prefab(name,fn,assets) return assets end
local four,six = dofile("tide_legion_td/scripts/prefabs/tlt_actor.lua")
assert(four==six)
return four
""")
paths = list(declared.values())
assert len(paths) == len(set(paths)), "duplicate actor archive"
assert all(not (MOD / f).exists() for f in OLD_ART), "obsolete troop files"
assert list((MOD / "anim").glob("*.zip")) == [MOD / ICON_PACK], "unexpected custom bank"
assert ICON_PACK.as_posix() in paths
builds = set()
for path in paths:
    local = Path(path) == ICON_PACK
    with ZipFile((MOD if local else GAME / "data") / path) as archive:
        if local:
            assert archive.testzip() is None
            assert struct.unpack_from("<II", archive.read("build.bin"), 8) == (4, 4)
            assert struct.unpack_from("<4I", archive.read("anim.bin"), 8) == (12, 12, 0, 12)
            assert archive.read("atlas-0.tex").startswith(b"KTEX")
        if "build.bin" in archive.namelist():
            build = archive.read("build.bin")
            assert build[:8] == b"BILD\x06\0\0\0", path
            symbols, frames, length = struct.unpack_from("<III", build, 8)
            assert symbols and frames and length, path
            name = build[20:20+length].decode().lower()
            if local:
                assert name == "tlt_elements"
            else:
                builds.add(name)
        if "anim.bin" in archive.namelist():
            assert archive.read("anim.bin")[:8] == b"ANIM\x04\0\0\0", path
art = lua.eval('require("tlt_art")')
for kind, count in (("guard", 12), ("send", 6), ("creep", 20), ("king", 1)):
    for i in range(1, count + 1):
        for boss in ((False, True) if kind == "creep" and i % 5 == 0 else (False,)):
            model = art.Get(kind, i, boss)
            assert model.build.lower() in builds, (kind, i, model.build)
waves = lua.eval('require("tlt_defs").waves')
for i in range(1, len(waves) + 1):
    front, back = (art.Get("creep", i, False, None, role) for role in ("melee", "ranged"))
    assert front.bank != back.bank, i
    assert art.Get("creep", i, False).build in (front.build, back.build), i
    names = [art.CreepName(i, role) for role in ("melee", "ranged")]
    assert all(names) and names[0] != names[1], i
    for model in (front, back):
        assert model.build.lower() in builds, (i, model.build)
        for element in range(1, 5):
            style = art.Style(model, element)
            assert 1 <= style <= 255 and (style - 1) % 4 + 1 == element, (i, model.bank)
    if waves[i].boss:
        assert art.Get("creep", i, False, None, "boss").build == art.Get("creep", i, True).build
        assert art.CreepName(i, "boss") == waves[i].name
for bank in [
    "gridplacer", "pirate_flag_pole", "townportal", "staff_purple_base_ground",
    "merm_guard_tower", "carpentry_station", "winona_catapult", "crafting_table",
]:
    assert (GAME / "data/anim" / (bank + ".zip")).is_file(), bank
for asset in ("tiles/lavaarena_floor_ms.xml", "tiles/lavaarena_floor_ms.tex",
              "textures/lavaarena_floor_noise.tex", "textures/lavaarena_floor_mini.tex"):
    assert (GAME / "data/levels" / asset).is_file(), asset
with ZipFile(GAME / "data/databundles/images.zip") as archive:
    for atlas, tex in [
        ("global", "square"), ("global_redux", "item_divider"), ("hud", "inv_slot"),
        ("frontend", "reset_icon"), ("global_redux", "shop_checkmark"),
        ("global_redux", "radiobutton_gold_off"),
    ]:
        assert f'"{tex}.tex"'.encode() in archive.read(f"images/{atlas}.xml"), tex
    icons = b"".join(archive.read(name) for name in archive.namelist()
                     if re.fullmatch(r"images/inventoryimages[0-9]+\.xml", name))
    for name in ("axe gears goldnugget log ruinshat oar townportaltalisman reskin_tool "
                 "amulet ruins_bat healingstaff cane yellowstaff hammer skull_wilson glasscutter footballhat").split():
        assert f'"{name}.tex"'.encode() in icons, name
    for spec in lua.eval('require("tlt_buffs").defs').values():
        assert f'"{spec.icon}.tex"'.encode() in icons, spec.icon
print("Native actor registrations, troop builds, DST and HUD assets passed", flush=True)
translate = lua.eval('function(key) return require("tlt_locale")(key) end')
code = lua.eval('require("tlt_locale").Code')
for src in (MOD / "scripts").rglob("*.lua"):
    content = src.read_text(encoding="utf8")
    for key in re.findall(r'\bT\("([^"]+)"', content):
        assert not re.search(r"[一-鿿]", translate(key)), (src, key)
    if src.stem in ("tlt_rules", "tlt_visit", "tlt_game"):
        for reason in re.findall(r'(?:return (?:false|nil),|self:Send\(link,|V.Notify\(game, player,)\s*"([^"]+)"', content):
            assert code(reason) != "failed", (src, reason)
for suite in ("battle", "island", "elements", "seats", "waves", "buffs", "buffcombat", "locale"):
    LuaRuntime().execute(f"dofile('tests/{suite}.lua')")
with ZipFile(GAME / "data/databundles/scripts.zip") as archive:
    lua.globals().package.preload["json"] = lua.compile(archive.read("scripts/json.lua").decode("utf-8-sig"), name="json")
    # Exercise the installed game's config lookup for both a local host and
    # a joining user. The client receives the room's settings as a flat map.
    lua.execute("ModIndex = {} ModManager = {} KnownModIndex = ModIndex")
    for module, function in (("modindex", "ModIndex:GetModConfigurationOptions_Internal"),
                             ("modutil", "GetModConfigData")):
        source = archive.read(f"scripts/{module}.lua").decode("utf-8-sig")
        lua.execute(re.search(r"^function " + function + r"\(.*?^end\b", source, re.M | re.S).group())
lua.execute("""
    dofile("tide_legion_td/modinfo.lua")
    local T = require("tlt_locale")
    local mod = {modinfo={configuration_options=configuration_options}}
    KnownModIndex.savedata = {known_mods={tide_legion_td=mod}}
    TheNet = {GetIsServer=function() return not mod.temp_enabled end, IsDedicated=function() return false end}
    for _,joining in ipairs({false,true}) do
        for _,room in ipairs({"en","zh"}) do
            for _,personal in ipairs({"server","en","zh"}) do
                mod.temp_enabled = joining
                mod.temp_config_options = joining and {language=room} or configuration_options
                configuration_options[1].saved_server = room
                configuration_options[2].saved_client = personal
                T.Configure(GetModConfigData("language","tide_legion_td"),
                    GetModConfigData("language_override","tide_legion_td",true))
                assert(T.en == (personal=="en" or personal=="server" and room=="en"))
            end
        end
    end
""")
lua.globals().validate_utf8 = lambda s: isinstance(s, str)
lua.execute("dofile('tests/rpc.lua')")
for language in ("en", "zh"):
    subprocess.check_call([sys.executable, "-B", "-X", "utf8", "tests/ui.py", language])
