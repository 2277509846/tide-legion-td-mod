"""Offline Tide Legion balance lab. Run with --menu for the Chinese launcher."""
import argparse
import os
import sys
import webbrowser
from zipfile import BadZipFile

from balancer import scenarios
from balancer.engine import ART, ROOT, STRATEGIES, Source, baseline_path
from balancer.run import STATE, default_base, execute, set_base, history


def positive(s):
    n=int(s)
    if n<1:
        raise argparse.ArgumentTypeError("必须为正整数")
    return n


def parser():
    p=argparse.ArgumentParser(description="潮汐军团 · 本地平衡测试，默认当前工作区对照固定基准，使用 36 个种子。")
    p.add_argument("--menu",action="store_true",help="打开交互菜单和方案编辑器")
    p.add_argument("--preset",choices=["quick","standard","release"],default="quick",help="36 / 100 / 1000 个种子")
    p.add_argument("--suite",choices=["standard","units","buffs","strategies"],default="standard",help="专项对照")
    p.add_argument("--strategy",choices=list(STRATEGIES),action="append",help="指定换边策略，可重复使用")
    p.add_argument("--team",action="store_true",help="策略作用于己方四路")
    p.add_argument("--seeds",type=positive,help="覆盖每组种子数，增益专项按自定局数运行")
    p.add_argument("--start",type=positive,default=1,help="起始种子")
    p.add_argument("--seed",type=positive,help="只跑这个种子")
    p.add_argument("--replay",action="store_true",help="逐波重新载入锁定快照，核对结果")
    p.add_argument("--workers",type=positive,default=min(6,os.cpu_count() or 1))
    p.add_argument("--baseline",help="本次使用的基准版本号或本地 ZIP 路径")
    p.add_argument("--set-baseline",help="更换默认基准并退出")
    p.add_argument("--scenario",action="append",default=[],help="试算参数 JSON 文件，可重复使用")
    p.add_argument("--targets",help="自定义阈值 JSON")
    p.add_argument("--extended",action="store_true",help="兼容原 12 / 36 局检查，默认对照 2.5.0")
    p.add_argument("--resume",nargs="?",const="last",help="从指定结果目录续跑，默认最近一次")
    p.add_argument("--strict",action="store_true",help="已确认的平衡警告返回退出码 1")
    p.add_argument("--open",action="store_true",help="完成后打开离线报告")
    return p


def ask_number(prompt, default):
    while True:
        text=input(f"{prompt}（回车使用 {default}） > ").strip()
        if not text:
            return default
        if text.isdecimal() and int(text)>0:
            return int(text)
        print("请输入正整数。")


def menu(args):
    args.open=True
    while True:
        print(f"""
  潮汐军团  /  平衡测试                           本地模拟
  当前基准  {baseline_path(default_base()).parent.name}     线程 {args.workers}     严格检查 {"开" if args.strict else "关"}

  1  快速测试      36 局           2  常规测试     100 局
  3  发布测试    1000 局           4  参数试算     编辑或加载方案
  5  兵种专项     500 个种子       6  增益专项     每张至少 200 组
  7  策略换边     单路或全队       8  指定种子     逐波复盘
  9  续跑上次任务                  B  切换历史基准
  T  修改线程数                    S  切换严格检查
  R  浏览历史报告                  0  退出""")
        choice=input("\n请选择，回车开始快速测试 > ").strip().upper() or "1"
        if choice=="0":
            return False
        if choice in ("1","2","3"):
            args.preset=("quick","standard","release")[int(choice)-1]
        elif choice=="4":
            path=scenarios.edit(ROOT/"balance_scenarios",Source().vm())
            if not path:
                continue
            args.scenario=[str(path)]
            args.seeds=ask_number("每个方案的种子数",36)
        elif choice=="5":
            args.suite="units"
            args.seeds=ask_number("兵种专项种子数",500)
        elif choice=="6":
            args.suite="buffs"
        elif choice=="7":
            print("  0  全部打法")
            for i,name in enumerate(STRATEGIES.values(),1):
                print(f"  {i}  {name}")
            selected=input("选择策略，回车全部 > ").strip() or "0"
            if not selected.isdecimal() or int(selected)>len(STRATEGIES):
                continue
            args.strategy=[list(STRATEGIES)[int(selected)-1]] if int(selected) else None
            args.team=input("1  单路轮换    2  四路协同（默认单路） > ").strip()=="2"
            args.suite="strategies"
            args.seeds=ask_number("每种打法换边组数",100)
        elif choice=="8":
            args.seed=ask_number("种子编号",1)
            args.replay=True
        elif choice=="9":
            if not (STATE/"last").is_file():
                print("尚未启动过任务。")
                continue
            args.resume="last"
        elif choice=="B":
            paths=sorted(ART.glob("v*/tide_legion_td.zip"),reverse=True)
            for i,path in enumerate(paths,1):
                print(f"  {i}  {path.parent.name}")
            raw=input("输入序号或其他本地安装包路径，回车返回 > ").strip().strip('"')
            if raw:
                if raw.isdecimal():
                    if not 1<=int(raw)<=len(paths):
                        continue
                    raw=paths[int(raw)-1]
                set_base(raw)
            continue
        elif choice=="S":
            args.strict=not args.strict
            continue
        elif choice=="T":
            args.workers=min(max(6,os.cpu_count() or 1),ask_number("并行线程数",args.workers))
            continue
        elif choice=="R":
            webbrowser.open(history().as_uri())
            continue
        else:
            continue
        return True


def main(argv=None):
    p=parser()
    args=p.parse_args(argv)
    if (args.team or args.strategy) and args.suite!="strategies":
        p.error("--team 和 --strategy 仅适用于 --suite strategies")
    try:
        if args.menu and not menu(args):
            return 0
        return execute(args)
    except KeyboardInterrupt:
        print("\n已停止。完成的对局会保留，下次可选 9 续跑。")
        return 130
    except (ValueError,RuntimeError,OSError,KeyError,TypeError,BadZipFile,EOFError) as e:
        print(f"\n测试未完成  {e}",file=sys.stderr)
        return 2


if __name__=="__main__":
    sys.exit(main())
