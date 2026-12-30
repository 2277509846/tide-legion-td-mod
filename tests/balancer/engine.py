"""Isolated Lua 5.1 source snapshots and deterministic match jobs."""
from __future__ import annotations

import hashlib
import json
import re
import sys
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
ART = ROOT / "art"
sys.path.insert(0, str(ROOT / ".test_tools"))
try:
    import lupa
    from lupa.lua51 import LuaRuntime, lua_type
except ImportError as e:
    raise SystemExit("缺少 Lua 5.1 版 Lupa。请在项目根目录运行\n"
                     "python -m pip install --target .test_tools --only-binary=:all: lupa") from e

PREFIX = "tide_legion_td/"
FIXED = "91969ab82a9e053cdf6936d65d53617da2928b244219bd3b166f11cc1a880ced"
DEFAULT = "2.6.0"
STRATEGIES = dict(economy="经济流", defense="防守流", send="持续进攻", burst="首领波集火",
                  king="王座流", attackbuff="偏攻选牌", defensebuff="偏守选牌")


def json_text(obj):
    return json.dumps(obj, ensure_ascii=False, sort_keys=True, allow_nan=False, separators=(",", ":"))


def digest(data):
    return hashlib.sha256(data).hexdigest()


def baseline_path(arg):
    value = str(arg)
    if re.fullmatch(r"v?\d+\.\d+\.\d+", value):
        return ART / ("v" + value.lstrip("v")) / "tide_legion_td.zip"
    return Path(arg).resolve()


def native(obj):
    if lua_type(obj) != "table":
        return obj
    if len(obj) > 0:
        return [native(obj[i]) for i in range(1, len(obj)+1)]
    return {key: native(value) for key, value in obj.items()} if next(iter(obj), None) is not None else []


class Source:
    """Take one snapshot at launch so concurrent edits cannot mix rules within a batch."""

    def __init__(self, archive=None):
        self.archive = archive
        if archive is None:
            self.files = {"scripts/" + f.name: f.read_bytes()
                          for f in (ROOT / "tide_legion_td/scripts").glob("tlt_*.lua")}
            self.files["modinfo.lua"] = (ROOT / "tide_legion_td/modinfo.lua").read_bytes()
        else:
            if not archive.is_file():
                raise ValueError(f"找不到基准包 {archive}")
            if archive.resolve() == baseline_path(DEFAULT).resolve() and digest(archive.read_bytes()) != FIXED:
                raise ValueError("2.6.0 基准压缩包校验未通过，请检查原始归档。")
            with ZipFile(archive) as z:
                self.files = {n[len(PREFIX):]: z.read(n) for n in z.namelist()
                              if n == PREFIX+"modinfo.lua" or re.fullmatch(PREFIX+r"scripts/tlt_\w+\.lua", n)}
        if not {"scripts/tlt_rules.lua", "scripts/tlt_battle.lua", "modinfo.lua"} <= self.files.keys():
            raise ValueError(f"不是有效的潮汐军团安装包 {archive}")
        self.version = re.search(r'(?m)^\s*version\s*=\s*["\']([^"\']+)',
                                 self.files["modinfo.lua"].decode("utf-8-sig"))[1]
        self.hash = digest(json_text({k: digest(v) for k,v in self.files.items()}).encode())
        self.modules = {Path(k).stem: v.decode("utf-8-sig") for k,v in self.files.items() if k!="modinfo.lua"}
        self.helpers = {f.stem: f.read_text(encoding="utf-8-sig") for f in HERE.glob("*.lua")
                        if f.stem in {"observer","simulator","strategies","tuning"}}
        self.engine = digest(json_text([self.helpers, digest(Path(__file__).read_bytes()),
                                        digest((HERE / "scenarios.py").read_bytes()),
                                        lupa.__version__, sys.version, sys.platform]).encode())
        vm = self.vm()
        self.catalog = native(vm.eval("require('simulator').catalog()"))
        self.can_trace = bool(vm.eval("require('tlt_battle').SetObserver ~= nil"))
        if self.can_trace and "observer" not in self.helpers:
            raise ValueError("缺少 observer.lua，无法启用战斗统计。")

    def save(self, path):
        with ZipFile(path, "w", ZIP_DEFLATED) as z:
            for k,v in self.files.items():
                z.writestr(PREFIX+k, v)

    def vm(self):
        vm = LuaRuntime(unpack_returned_tuples=True, register_eval=False, register_builtins=False)
        vm.execute("""
            package.path, package.cpath = "", ""
            package.loaders = {package.loaders[1]}
            package.loadlib, io, os, debug, python, loadfile, dofile = nil,nil,nil,nil,nil,nil,nil
            for _, k in ipairs({"os","io","debug","python"}) do package.loaded[k]=nil end
        """)
        preload = vm.globals().package.preload
        for name, source in {**self.modules, **self.helpers}.items():
            preload[name] = vm.compile(source, name=self.version+"/"+name)
        if "tlt_locale" in self.modules:
            vm.execute("require('tlt_locale').Configure('zh')")
        return vm

    def trial(self, seed, *, changes=None, suite="standard", observe=True, replay=False,
              strategy=None, side=1, lane=0):
        vm = self.vm()
        if changes:
            from .scenarios import apply
            apply(vm, changes)
        if strategy:
            vm.eval("require('strategies').install")(strategy, side, lane)
        options = vm.table(observe=observe and self.can_trace, replay=replay,
                           units=suite=="units", buffs=suite=="buffs")
        result = native(vm.eval("require('simulator').run")(seed, options))
        if strategy:
            result.update(strategy=strategy, side=side, lane=lane)
        validate(result, seed, len(self.catalog["creep"]))
        return result


def validate(m, seed, last):
    if not (m["seed"] == seed and m["winner"] in (0,1,2) and 1 <= m["wave"] == len(m["waves"]) <= last
            and sum(w["leaks"] for w in m["waves"]) == m["first"]+m["second"]
            and sum(w["steps"] for w in m["waves"]) == m["ticks"]):
        raise ValueError(f"种子 {seed} 的结果校验失败")
    for i,w in enumerate(m["waves"],1):
        if not (w["wave"] == i and len(w["lanes"]) == 8 and len(w["teams"]) == 2
                and sum(l["leaks"] for l in w["lanes"]) == w["leaks"] <= w["enemies"]
                and all(0<=t["hp"]<=t["maxhp"] for t in w["teams"])):
            raise ValueError(f"种子 {seed} 第 {i} 波数据不一致")
