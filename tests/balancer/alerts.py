"""Seed-level confidence intervals. Wave comparisons use only common surviving seeds."""
import math
import random
from statistics import mean, median, stdev


def check_targets(config):
    def valid(x):
        return type(x) in (int,float) and math.isfinite(x) and x>=0
    if type(config.get("min_seeds")) is not int or config["min_seeds"]<2:
        raise ValueError("min_seeds 至少为 2")
    for key in ("change_points","change_pct","timeout_pct_max"):
        if not valid(config[key]) or config[key]<=0:
            raise ValueError(f"阈值 {key} 必须为正数")
    for group,keys in ((config,("minutes","early_win_pct","first_win_pct")),
                       (config["lane_leaks_pct"],("1-8","9-15","16-19","boss","final"))):
        for k in keys:
            a,b=group[k]
            if not valid(a) or not valid(b) or b<a or (b>100 and k!="minutes"):
                raise ValueError(f"无效的目标区间 {k}")
    return config


def interval(xs,ys=None,kind="avg"):
    n=len(xs)
    if kind=="median":
        # Resample the same indices for both medians; this estimates the
        # difference of medians, which need not equal the median difference.
        if ys is not None and xs==ys:
            return 0,0
        rng=random.Random(12)
        samples=[]
        for _ in range(400):
            ix=rng.choices(range(n),k=n)
            samples.append(median(xs[i] for i in ix)-(median(ys[i] for i in ix) if ys else 0))
        samples.sort()
        return samples[9],samples[390]
    if ys is None and kind=="rate":
        # Wilson interval for a match outcome, including a 0% result.
        p,z=mean(xs)/100,1.96
        mid,spread=p+z*z/(2*n),z*math.sqrt((p*(1-p)+z*z/(4*n))/n)
        return tuple(100*x/(1+z*z/n) for x in (mid-spread,mid+spread))
    vals=xs if ys is None else [a-b for a,b in zip(xs,ys)]
    mid=mean(vals)
    half=1.96*stdev(vals)/math.sqrt(n) if n>1 else 0
    return mid-half,mid+half


def assess(dataset,current,other,reference,limits,last=20):
    alerts,changes,intervals=[],[],[]
    minimum=limits["min_seeds"]
    def add(metric,values,base=None,*,kind="avg",target=None,wave=None,rate=False):
        seeds=sorted(values)
        if not seeds:
            return
        stat=median if kind=="median" else mean
        xs=[values[s] for s in seeds]
        value=stat(xs)
        low,high=interval(xs,kind=kind)
        # Lanes share commanders' outcomes and a common elemental draw.
        # Use one observation per seed, not a binomial model over 8*n lanes.
        if rate and min(xs)==max(xs) and value in (0,100):
            low,high=interval(xs,kind="rate")
        if rate:
            low,high=max(0,low),min(100,high)
        intervals.append({"指标":metric,"波次":wave,"样本":len(xs),"当前":round(value,3),
                          "95% 下界":round(low,3) if len(xs)>1 else None,
                          "95% 上界":round(high,3) if len(xs)>1 else None})
        def warn(level,now,label,seed,note,n):
            if n<minimum:
                level="样本不足"
                note=f"{n} 个种子，至少需要 {minimum} 个。"+note
            alerts.append({"级别":level,"指标":metric,"当前":round(now,3),"目标或基准":label,
                           "波次":wave,"种子":seed,"说明":note})
        if target:
            lower,upper=target
            exclusive=metric=="超时率"
            if value<lower or (value>=upper if exclusive else value>upper):
                outside=high<lower or (low>=upper if exclusive else low>upper)
                peak=(min if value<lower else max)(seeds,key=values.get)
                note="低于目标" if value<lower else "超过目标"
                if len(xs)>1:
                    note+=f"，95% 区间 {low:.2f}～{high:.2f}"
                label=(f"<{upper}" if exclusive else f"{lower}～{upper}")+("%" if rate else "")
                warn("警告" if outside else "提示",value,label,peak,note,len(xs))
        if not base:
            return
        shared=sorted(set(values)&set(base))
        if not shared:
            return
        a,b=[values[i] for i in shared],[base[i] for i in shared]
        current_val,old=stat(a),stat(b)
        diff=current_val-old
        lo,hi=interval(a,b,kind)
        relative=100*diff/abs(old) if old else None
        changes.append({"指标":metric,"波次":wave,"配对种子":len(a),"对照":round(old,3),
                        "当前":round(current_val,3),"差值":round(diff,3),
                        "相对变化率":round(relative,2) if relative is not None else None,
                        "差值下界 95%":round(lo,3) if len(a)>1 else None,
                        "差值上界 95%":round(hi,3) if len(a)>1 else None})
        threshold=limits["change_points"] if rate else abs(old)*limits["change_pct"]/100
        if diff and abs(diff)>=threshold:
            largest=max(shared,key=lambda i:abs(values[i]-base[i]))
            strength="警告" if lo>=threshold and lo>0 or hi<=-threshold and hi<0 else "提示"
            size=f"{diff:+.2f} 个百分点" if rate else (f"{relative:+.1f}%" if old else f"{diff:+.2f}")
            warn(strength,current_val,f"{reference} {old:.2f}",largest,"相对对照变化 "+size,len(a))

    def all_seeds(rows,fn):
        return {m["seed"]:fn(m) for m in rows}
    for label,fn,kind,key,rate in [
        ("预计时长",lambda m:m["ticks"]/600+m["prep"]/60,"median","minutes",False),
        ("战斗时长",lambda m:m["ticks"]/600,"median",None,False),
        ("漏怪中位数",lambda m:m["first"]+m["second"],"median",None,False),
        ("提前决胜率",lambda m:100*int(m["wave"]<last),"rate","early_win_pct",True),
        ("首方胜率",lambda m:100*int(m["winner"]==1),"rate","first_win_pct",True),
        ("平局率",lambda m:100*int(m["winner"]==0),"rate",None,True),
        ("全局王座失血",lambda m:sum(t["hurt"] for w in m["waves"] for t in w["teams"]),"avg",None,False),
        ("超时率",lambda m:100*sum(w["timeout"] for w in m["waves"])/m["wave"],"avg","timeout",True)]:
        target=[0,limits["timeout_pct_max"]] if key=="timeout" else limits.get(key)
        add(label,all_seeds(current,fn),all_seeds(other,fn),kind=kind,target=target,rate=rate)
    for i in range(last):
        a,b=({m["seed"]:m["waves"][i] for m in rows if m["wave"]>i} for rows in (current,other))
        if not a:
            break
        key=("final" if i+1==last else "boss" if next(iter(a.values())).get("boss")
             else "1-8" if i<8 else "9-15" if i<15 else "16-19")
        for label,fn,rate,target in [
            ("漏线率",lambda w:w["broken"]*12.5,True,limits["lane_leaks_pct"][key]),
            ("战斗秒中位数",lambda w:w["steps"]/10,False,None),
            ("每局王座失血",lambda w:sum(t["hurt"] for t in w["teams"]),False,None),
            ("每路金币收入",lambda w:w["eco"]["income"],False,None),
            ("每路守军投入",lambda w:w["eco"]["invest"],False,None)]:
            add(label,{k:fn(v) for k,v in a.items()},{k:fn(v) for k,v in b.items()},
                kind="median" if label=="战斗秒中位数" else "avg",target=target,wave=i+1,rate=rate)
    dataset["alerts"]=sorted(alerts,key=lambda a:{"警告":0,"提示":1,"样本不足":2}[a["级别"]])
    dataset["tables"]["置信区间"]=intervals
    if changes:
        dataset["tables"]["版本差异"]=changes
    return any(row["级别"]=="警告" for row in alerts)
