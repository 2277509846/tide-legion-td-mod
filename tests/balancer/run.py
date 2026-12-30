"""Build a self-contained batch directory. The installation tree is never opened."""
from collections import Counter
from datetime import datetime
from html import escape
import json
import os
from pathlib import Path
import sys
import webbrowser

from . import analysis, report, scenarios
from .alerts import assess, check_targets
from .engine import HERE, ROOT, Source, STRATEGIES, DEFAULT, baseline_path, digest, json_text, lupa
from .jobs import Batch, atomic, read

STATE = ROOT/".test_balance"
REPORTS = ROOT/"balance_reports"
PRESETS = {"quick":36,"standard":100,"release":1000}
TITLES = {"quick":"快速测试","standard":"常规测试","release":"发布测试",
          "units":"兵种移除对照","buffs":"增益三选一对照","strategies":"换边策略专项"}


def save_json(path,obj):
    atomic(path,json.dumps(obj,ensure_ascii=False,allow_nan=False,indent=2).encode())


def load_json(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def history():
    """List only completed batches. Avoid parsing megabytes of replay JSON."""
    links=[]
    for meta in sorted(REPORTS.glob("*/overview.json"), reverse=True):
        if not (meta.parent/"index.html").is_file() or not meta.parent.name.replace("_","").isdigit():
            continue
        try:
            info=load_json(meta)
            label=escape(str(info["title"]))
            text=escape(str(info["text"]))
        except (ValueError,KeyError,TypeError,OSError):
            continue
        links.append(f'<a href="{meta.parent.name}/index.html"><strong>{label}</strong><span>{text}</span></a>')
    head="""<!doctype html><html lang="zh-CN"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>潮汐军团 · 本地报告</title>
<style>body{color:#143440;background:#eff5f3;font:16px/1.65 'Microsoft YaHei',sans-serif;
 margin:5vh auto;padding:0 1em;max-width:56em}a{background:white;color:inherit;display:block;
 padding:1em 1.4em;border-radius:10px;border-left:5px solid #168474;margin:.8em 0;text-decoration:none}
 a:hover{box-shadow:0 3px 15px #23464a28}span{display:block;font-size:14px;color:#506572}</style>
<h1>潮汐军团 · 本地平衡报告</h1>"""
    path=REPORTS/"index.html"
    atomic(path,(head+("".join(links) or "完成一次测试后，可在这里打开报告。")+"</html>").encode())
    return path


def default_base():
    path=STATE/"baseline.json"
    return load_json(path)["path"] if path.is_file() else DEFAULT


def set_base(arg):
    path=baseline_path(arg)
    src=Source(path)
    save_json(STATE/"baseline.json",{"path":str(path),"version":src.version,"hash":src.hash})
    print(f"默认基准已切换到 v{src.version}  {path}")


def options(args):
    path=baseline_path(args.baseline or ("2.5.0" if args.extended else default_base()))
    suite=args.suite
    if args.seed is not None and args.seeds is not None:
        raise ValueError("--seed 只跑单个种子，批量测试请用 --start 和 --seeds")
    if args.extended and (args.seeds or args.seed or args.start!=1 or suite!="standard" or args.scenario):
        raise ValueError("--extended 为原版回归检查，请单独使用")
    count=args.seeds or {"units":500,"strategies":100,"buffs":60}.get(suite,PRESETS[args.preset])
    start=args.seed if args.seed is not None else args.start
    if args.seed is not None:
        count=1
    if args.extended:
        count=36
    if start<1 or count<1 or start+count>2147483646:
        raise ValueError("请输入有效的正整数种子和局数")
    variants=[]
    for f in args.scenario:
        f=Path(f)
        if not f.is_file() and f.name=="wave13.json" and f.parent==Path("."):
            f=HERE/f.name
        variants.extend(scenarios.load(f))
    if len({v["name"] for v in variants})!=len(variants):
        raise ValueError("试算方案重名，请修改名称")
    targets=check_targets(load_json(Path(args.targets) if args.targets else HERE/"targets.json"))
    title="专项复盘" if args.replay else TITLES[suite if suite!="standard" else args.preset]
    if args.extended:
        title="历史版本回归"
    if suite=="strategies":
        title+=" · "+("四路协同" if args.team else "单路轮换")
    if variants:
        title="参数试算 · "+title
    return dict(title=title,baseline=str(path),start=start,count=count,
                suite=suite,replay=args.replay,targets=targets,strict=args.strict,
                extended=args.extended,variants=variants,
                auto_cards=suite=="buffs" and args.seed is None and args.seeds is None,
                team=args.team,strategy=args.strategy or list(STRATEGIES))


def play(folder,src,group,workers,cfg,version,base):
    isbase=version=="baseline"
    suite="standard" if isbase or cfg["suite"]=="strategies" else cfg["suite"]
    opts=dict(suite=suite,changes=group["changes"],replay=cfg["replay"])
    batch=Batch(folder/"raw"/str(version),src,workers,STATE/"cache" if isbase else None)
    start=cfg["start"]
    count=cfg["count"] if not isbase else base
    paths=[]
    while True:
        paths+=batch.run(group["name"],[(str(seed),seed,opts) for seed in range(start,start+count)])
        if suite!="buffs" or not cfg["auto_cards"]:
            break
        hits=Counter(card["id"] for p in paths for t in read(p)["cards"] for card in t["cards"])
        minimum=min(hits[i+1] for i in range(len(src.catalog["buff"])))
        if minimum>=200:
            break
        if len(paths)>=500:
            raise ValueError(f"增益最少仅有 {minimum} 组，检查是否有无法发出的牌或提前决胜")
        start+=count
        count=10
        print(f"最少 {minimum} 组，追加 10 个种子")
    return paths


def write_replays(folder,index,paths,src,dataset,inline):
    from .replay import detail, write
    target=folder/"replays"/str(index)
    target.mkdir(parents=True,exist_ok=True)
    selected={a["种子"] for a in dataset["alerts"][:12]}
    selected.update(int(p.name.split(".")[0]) for p in paths[:2])
    for path in paths:
        m=read(path)
        seed=m["seed"]
        write(target/f"{seed}.html",m,src.catalog,dataset["name"])
        if seed in selected:
            inline[f"{index}/{seed}"]=detail(m,src.catalog)


def strategies(folder,src,index,cfg,workers,changes):
    batch=Batch(folder/"strategies"/str(index),src,workers)
    jobs=[]
    for name in cfg["strategy"]:
        for seed in range(cfg["start"],cfg["start"]+cfg["count"]):
            lane=0 if cfg["team"] else 1+(seed-1)%4
            for side in (1,2):
                jobs.append((f"{name}-{seed}-{side}",seed,
                             dict(changes=changes,observe=False,strategy=name,side=side,lane=lane)))
    return analysis.strategy_rows(batch.run("策略换边 · "+("四路协同" if cfg["team"] else "单路轮换"),jobs))


def compatible_engine(source, expected):
    if source.engine == expected:
        return True
    # Pre-release batches included one extra Lupa search directory. Rebuild
    # their fingerprint from bytes only, without looking up that directory.
    code = (HERE / "engine.py").read_bytes().replace(
        b'sys.path.insert(0, str(ROOT / ".test_tools"))',
        b'sys.path[:0] = [str(ROOT / ".test_tools"), str(ROOT.parent / "dontstarvemod/.test_tools")]',
        1)
    previous = [source.helpers, digest(code), digest((HERE / "scenarios.py").read_bytes()),
                lupa.__version__, sys.version, sys.platform]
    return digest(json_text(previous).encode()) == expected


def execute(args):
    if args.set_baseline:
        set_base(args.set_baseline)
        return 0
    if args.resume:
        folder=(Path((STATE/"last").read_text(encoding="utf8")) if args.resume=="last"
                else Path(args.resume).resolve())
        cfg=load_json(folder/"run.json")
        source=Source(folder/"workspace.zip")
        old=Source(folder/"baseline.zip")
        if ((source.hash,old.hash)!=(cfg["sourceHash"],cfg["baseHash"])
                or not compatible_engine(source,cfg["engineHash"])):
            raise ValueError("模拟脚本或统计接口已更改，不能混用旧数据。请重新启动一次测试。")
        # Keep the original per-match keys throughout this batch.
        source.engine = old.engine = cfg["engineHash"]
    else:
        cfg=options(args)
        source=Source()
        old=Source(Path(cfg["baseline"]))
        if not args.baseline and not args.extended and (STATE/"baseline.json").exists():
            if load_json(STATE/"baseline.json")["hash"]!=old.hash:
                raise ValueError("默认基准包内容已变化，请在菜单中明确指定新的基准。")
        if not source.can_trace:
            raise ValueError("当前工作区缺少战斗观察接口")
        cfg.update(sourceHash=source.hash,baseHash=old.hash,engineHash=source.engine)
        folder=REPORTS/datetime.now().strftime("%Y%m%d_%H%M%S_%f")
    workers=args.workers
    if not 1<=workers<=max(6,os.cpu_count() or 1):
        raise ValueError("线程数应在 1 到本机逻辑处理器数之间")
    groups=[{"name":"当前工作区","changes":{}},*cfg["variants"],{"name":"基准 v"+old.version,"changes":{}}]
    if len(set(g["name"] for g in groups))!=len(groups):
        raise ValueError("试算名称与工作区或基准重名")
    previews=[scenarios.apply(source.vm(),g["changes"]) for g in groups]
    if not args.resume:
        folder.mkdir(parents=True,exist_ok=False)
        source.save(folder/"workspace.zip")
        old.save(folder/"baseline.zip")
        save_json(folder/"run.json",cfg)
    atomic(STATE/"last",str(folder).encode())
    print(f"{cfg['title']}  ·  基准 v{old.version}  ·  种子从 {cfg['start']} 开始\n结果目录 {folder}")
    for i,rows in enumerate(previews):
        for r in rows:
            print(f"  {groups[i]['name']}   {r['name']}    {r['before']} → {r['after']}")
    started=datetime.fromtimestamp((folder/"workspace.zip").stat().st_mtime)
    data={"title":"潮汐军团 · 平衡测试","time":started.strftime("%Y-%m-%d %H:%M"),
          "suite":cfg["title"],"baseline":"v"+old.version,"datasets":[],"replays":{}}
    records=[]
    files=[]
    last=len(groups)-1
    for i,g in enumerate(groups):
        src=old if i==last else source
        total=len(files[0]) if files else cfg["count"]
        paths=play(folder,src,g,workers,cfg,"baseline" if i==last else i,total)
        dataset,ms=analysis.aggregate(paths,src,g["name"],g["changes"])
        dataset["compareIndex"]=None if i==last else last if i==0 else 0
        if previews[i]:
            dataset["tables"]["参数试算"]=[{"项目":r["name"],"参数":r["key"],"原值":r["before"],
                                       "生效值":r["after"]} for r in previews[i]]
        if cfg["suite"]=="strategies" and i!=last:
            dataset["tables"]["策略"]=strategies(folder,src,i,cfg,workers,g["changes"])
        # A release batch may contain thousands of games. Keep only metrics used
        # by paired comparisons. All raw lane records remain in the batch.
        for m in ms:
            for w in m["waves"]:
                w.pop("roles")
        files.append(paths)
        records.append(ms)
        data["datasets"].append(dataset)
    failed=False
    for i,ds in enumerate(data["datasets"]):
        j=ds["compareIndex"]
        src=old if i==last else source
        if j is not None:
            alert=assess(ds,records[i],records[j],groups[j]["name"],cfg["targets"],len(src.catalog["creep"]))
            failed|=alert
        else:
            assess(ds,records[i],[],"",cfg["targets"],len(src.catalog["creep"]))
        write_replays(folder,i,files[i],src,ds,data["replays"])
        s=ds["summary"]
        print(f"{ds['name']}  ·  {ds['n']} 局，中位 {s['预计时长']} 分钟，漏怪 {s['漏怪中位数']}，"
              f"打到末波 {s['打到末波']} 局，警告 {sum(a['级别']=='警告' for a in ds['alerts'])} 条")
    save_json(folder/"results.json",data)
    path=folder/"index.html"
    report.write(path,data)
    overview=data["datasets"][0]
    save_json(folder/"overview.json",{
        "title":f"{cfg['title']}　·　{overview['n']} 个种子　·　{data['baseline']} 基准",
        "text":f"{data['time']}　工作区 v{source.version}　预计时长中位数 {overview['summary']['预计时长']} 分钟"
               f"　{sum(a['级别']=='警告' for a in overview['alerts'])} 条警告"})
    history()
    print(f"\n报告已生成  {path}")
    if args.open:
        webbrowser.open(path.as_uri())
    if cfg["extended"]:
        for rows,bound in ((records[0][:12],10),(records[0],30)):
            s=analysis.summary(rows,20)
            if rows[0]["wave"]!=20 or s["打到末波"]<bound or not 25<=s["预计时长"]<=35:
                print("原版时长或终波回归检查失败")
                return 1
        print("原版 12 / 36 局回归检查通过")
    if (cfg["strict"] or args.strict) and failed:
        print("严格检查未通过，请查看报告中的警告。")
        return 1
    return 0
