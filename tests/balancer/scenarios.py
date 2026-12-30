"""Chinese scenario editor and numeric overrides for an isolated Lua VM."""
import json
import math
from datetime import datetime
from pathlib import Path


def _unique(pairs):
    data = {}
    for key, value in pairs:
        if key in data:
            raise ValueError(f"试算文件中有重复键 {key}")
        data[key] = value
    return data


def _numbers(changes):
    if not isinstance(changes, dict) or not changes:
        raise ValueError("每个方案的 changes 都需要至少一个参数")
    for key, v in changes.items():
        if (not isinstance(key, str) or type(v) not in (int, float)
                or (isinstance(v, float) and not math.isfinite(v))):
            raise ValueError(f"参数 {key} 需要有限数值")


def load(path: Path) -> list[dict]:
    """Read a batch. Version-dependent keys and limits are checked by apply()."""
    variants = json.loads(Path(path).read_text(encoding="utf-8-sig"), object_pairs_hook=_unique)
    if not isinstance(variants, list) or not variants:
        raise ValueError("试算文件应是由一个或多个方案组成的 JSON 数组")
    names = set()
    for variant in variants:
        if not isinstance(variant, dict) or variant.keys() != {"name", "changes"}:
            raise ValueError("每个方案需包含 name 和 changes 两项")
        name = variant["name"]
        if not isinstance(name, str) or not name.strip() or name.strip() in names:
            raise ValueError("方案名称不能为空或重复")
        variant["name"] = name.strip()
        names.add(variant["name"])
        _numbers(variant["changes"])
    return variants


def _catalog(lua):
    module = lua.eval('require("tuning")')
    fields = [dict(module.fields[i].items()) for i in range(1, len(module.fields) + 1)]
    return module, {f["key"]: f for f in fields}


def _limits(f):
    suffix = {1: "，整数", 0: ""}.get(f["step"], f"，步长 {f['step']}")
    return f"{f['minimum']}～{f['maximum']}{suffix}"


def _preview(fields, changes):
    _numbers(changes)
    result = []
    values = dict(changes)
    for key, v in changes.items():
        if key not in fields:
            raise ValueError(f"当前版本不支持参数 {key}")
        f = fields[key]
        step = f["step"]
        if not f["minimum"] <= v <= f["maximum"] or (step and abs(v/step-round(v/step)) > 1e-9):
            raise ValueError(f"{key} 应为 {_limits(f)}")
        if key.startswith("wave.") and ".normal." in key:
            for role in ("melee", "ranged"):
                if key.replace(".normal.", f".{role}.") in changes:
                    raise ValueError(f"{key} 与单独的近战或远程设置冲突，请删除其中一项")
        # A send normally adds one gold of income per ten wood spent.
        # An explicit income overrides this relation in the same trial.
        if key.startswith("send.") and key.endswith(".cost"):
            values.setdefault(key.removesuffix("cost") + "income", int(v / 10))
    for key, value in values.items():
        f = fields[key]
        label = f"{f['item']} · {f['title']}" + ("（自动）" if key not in changes else "")
        result.append(dict(key=key, name=label, before=f["before"], after=value))
    return result


def apply(lua, changes: dict) -> list[dict]:
    """Validate the complete batch before modifying this VM. Store no global state."""
    if changes == {}:
        return []
    module, fields = _catalog(lua)
    rows = _preview(fields, changes)
    module.apply(lua.table_from({r["key"]: r["after"] for r in rows}))
    return rows


def _choose(title, labels, back="返回"):
    print(f"\n{title}")
    for i, label in enumerate(labels, 1):
        print(f"{i:>3}  {label}")
    while True:
        choice = input(f"请输入编号，回车{back} > ").strip()
        if not choice or choice == "0":
            return None
        if choice.isdecimal() and 1 <= int(choice) <= len(labels):
            return int(choice) - 1
        print("请输入列表中的编号")


def _select_field(fields, changes):
    options = list(fields.values())
    for key, title in (("group", "参数分类"), ("item", "调整对象")):
        labels = list(dict.fromkeys(f[key] for f in options))
        i = _choose(title, labels) if len(labels) > 1 else 0
        if i is None:
            return
        options = [f for f in options if f[key] == labels[i]]
    labels = [f"{f['title']}   原值 {f['before']}" +
              (f"  →  {changes[f['key']]}" if f["key"] in changes else "") for f in options]
    i = _choose("选择参数", labels)
    if i is None:
        return
    f = options[i]
    while True:
        raw = input(f"{f['key']}   {_limits(f)}，回车取消 > ").strip()
        if not raw:
            return
        try:
            value = float(raw)
            trial = {**changes, f["key"]: int(value) if value.is_integer() else value}
            _preview(fields, trial)
        except ValueError as exc:
            print(f"输入无效。{exc}")
            continue
        changes.update(trial)
        return


def _show(fields, variant):
    print(f"\n{variant['name']}")
    if variant["changes"]:
        for row in _preview(fields, variant["changes"]):
            print(f"  {row['name']}    {row['before']} → {row['after']}")


def _draft(fields, variants):
    name = input("输入新方案名称，回车取消 > ").strip()
    if not name or any(v["name"] == name for v in variants):
        if name:
            print("该名称已存在，请换一个名称")
        return
    changes = {}
    if variants:
        i = _choose("复制已有方案的参数", [v["name"] for v in variants], "从默认值开始")
        if i is not None:
            changes.update(variants[i]["changes"])
    variant = dict(name=name, changes=changes)
    while True:
        _show(fields, variant)
        i = _choose("编辑方案", ["添加或调整参数", "删除参数", "完成此方案"], "舍弃此方案")
        if i is None:
            return
        if i == 0:
            _select_field(fields, changes)
        elif i == 1 and changes:
            keys = list(changes)
            j = _choose("删除参数", keys)
            if j is not None:
                del changes[keys[j]]
        elif i == 2:
            if changes:
                variants.append(variant)
                return
            print("请先选择要调整的参数")


def edit(folder: Path, lua) -> Path | None:
    """Choose an existing batch, build a new one or save a copy with edits."""
    _, fields = _catalog(lua)
    folder = Path(folder)
    folder.mkdir(exist_ok=True, parents=True)
    example = Path(__file__).with_name("wave13.json")
    paths = [example, *[p for p in sorted(folder.glob("*.json"), reverse=True)
                        if p.resolve() != example.resolve()]]
    variants = []
    selection = _choose("试算方案 · 仅影响此次模拟",
                        ["新建一组方案", "示例 · 第 13 波普通怪攻击力 19 与 18",
                         *[p.name for p in paths[1:]]])
    if selection is None:
        return None
    if selection:
        variants = load(paths[selection-1])
    else:
        _draft(fields, variants)
    changed = not selection
    while True:
        for v in variants:
            _show(fields, v)
        i = _choose("多方案试算", ["保存并测试" if changed else "使用此文件测试",
                                     "添加方案", "删除方案"], "取消")
        if i is None:
            return None
        if i == 0:
            if not variants:
                print("请先添加至少一个方案")
                continue
            if not changed:
                return paths[selection-1]
            dest = folder / (datetime.now().strftime("trial_%Y%m%d_%H%M%S_%f") + ".json")
            with dest.open("x", encoding="utf-8") as out:
                json.dump(variants, out, ensure_ascii=False, indent=2)
                out.write("\n")
            print(f"已保存试算方案至 {dest}")
            return dest
        if i == 1:
            _draft(fields, variants)
            changed = True
        elif variants:
            j = _choose("删除方案", [v["name"] for v in variants])
            if j is not None:
                del variants[j]
                changed = True
