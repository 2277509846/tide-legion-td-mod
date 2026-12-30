"""Aggregate observations by match. Never count eight lanes as eight independent seeds."""
from collections import Counter, defaultdict
from statistics import mean, median

from .engine import STRATEGIES
from .jobs import read
from .alerts import interval
from .scenarios import apply

SIDES = ["平局","甲","乙"]
REASONS = {"hp":"血量","leaks":"漏怪","kill":"击破","draw":"平局"}
ROLES = {"melee":"近战","ranged":"远程","boss":"首领","send":"增援","ordinary":"普通怪"}


def pct(x,n):
    return round(100*x/n,2) if n else None


def avg(rows,k):
    return round(mean(r[k] for r in rows),2)


def match_row(m):
    return {"种子":m["seed"],"预计分钟":round((m["ticks"]/10+m["prep"])/60,2),
            "战斗分钟":round(m["ticks"]/600,2),"终波":m["wave"],"胜方":SIDES[m["winner"]],
            "决胜":REASONS[m["reason"]],"甲方漏怪":m["first"],"乙方漏怪":m["second"],
            "甲方失血":sum(w["teams"][0]["hurt"] for w in m["waves"]),
            "乙方失血":sum(w["teams"][1]["hurt"] for w in m["waves"])}


def summary(matches,last):
    n=len(matches)
    counts=Counter(m["reason"] for m in matches if m["winner"]!=0)
    return {"预计时长":round(median(m["ticks"]/600+m["prep"]/60 for m in matches),2),
            "战斗时长":round(median(m["ticks"]/600 for m in matches),2),
            "漏怪中位数":median(m["first"]+m["second"] for m in matches),
            "提前决胜率":pct(sum(m["wave"]<last for m in matches),n),
            "首方胜率":pct(sum(m["winner"]==1 for m in matches),n),
            "平局率":pct(sum(m["winner"]==0 for m in matches),n),
            "超时率":round(mean(100*sum(w["timeout"] for w in m["waves"])/m["wave"] for m in matches),2),
            "打到末波":sum(m["wave"]==last for m in matches),
            "王座无损局":sum(not any(t["hurt"] for w in m["waves"] for t in w["teams"]) for m in matches),
            "击破决胜":counts["kill"],"血量决胜":counts["hp"],"漏怪决胜":counts["leaks"]}


def wave_rows(matches,catalog):
    waves,economy,kings,pairs=[],[],[],defaultdict(list)
    for i,name in enumerate(catalog["creep"]):
        g=[m["waves"][i] for m in matches if m["wave"]>i]
        n=len(g)
        if not n:
            continue
        teams=[t for w in g for t in w["teams"]]
        lost=sum(t["hurt"] for t in teams)
        total=sum(w["enemies"] for w in g)
        leaks=sum(w["leaks"] for w in g)
        row={"波次":i+1,"名称":name,"样本":n,"漏线率":pct(sum(w["broken"] for w in g),8*n),
             "漏怪率":pct(leaks,total),"战斗秒":median(w["steps"] for w in g)/10,
             "超时率":pct(sum(w["timeout"] for w in g),n),"王座失血":lost,
             "受击率":pct(sum(t["hurt"]>0 for t in teams),2*n),"漏怪总数":leaks,"出怪总数":total}
        for key,label in ROLES.items():
            counts=Counter()
            for w in g:
                counts.update(w["roles"].get(key,{}))
            if key=="ordinary" and not counts:
                continue
            if key in ("melee","ranged") and not counts:
                row[label]=row[label+"漏怪率"]=None
            else:
                row[label]=round(counts["n"]/(n*8),2)
                row[label+"漏怪率"]=pct(counts["leaks"],counts["n"])
        waves.append(row)
        for w in g:
            if "pair" in w:
                pairs[w["pair"]].append(w)
        economy.append({"波次":i+1,**{cn:round(mean(w["eco"][k] for w in g),2)
                        for k,cn in ECO.items()},"王座投入":avg(teams,"kingCost")})
        kings.append({"波次":i+1,"样本":2*n,"受击率":row["受击率"],"总失血":lost,
                      "平均失血":avg(teams,"hurt"),"平均回血":avg(teams,"heal"),
                      "血量剩余率":round(mean(100*t["hp"]/t["maxhp"] for t in teams),2),
                      "击破数":sum(t["hp"]==0 for t in teams),
                      **{k:round(mean(t["levels"][j] for t in teams),2)
                         for j,k in enumerate(("生命等级","攻击等级","回复等级"))}})
    combos=[{"组合":" + ".join(catalog["element"][int(i)-1] for i in k.split("-")),
             "波样本":len(g),"漏线率":pct(sum(w["broken"] for w in g),len(g)*8),
             "漏怪率":pct(sum(w["leaks"] for w in g),sum(w["enemies"] for w in g)),
             "平均战斗秒":round(mean(w["steps"] for w in g)/10,2)}
            for k,g in sorted(pairs.items())]
    return waves,economy,kings,combos


ECO={"gold":"金币","wood":"木材","income":"收入","woodYield":"木产量","workers":"工人",
     "tech":"科技","invest":"守军投入","bounty":"赏金","support":"支援击杀"}


def contributions(r):
    n=r["count"]
    return {"出场":n,"存活率":pct(r["alive"],n),
            **{name:round(r[key]/n,2) if n else None for key,name in [
                ("damage","场均伤害"),("taken","承伤"),("healing","治疗"),("shield","吸收"),
                ("control","控制秒"),("mitigation","减伤"),("aura","光环秒"),("kills","击杀"),
                ("supportKills","支援击杀"),("blocks","格挡")]}}


def impact(a,b):
    """Positive values always favor the commander fielding the unit/card."""
    return {"减少己方漏怪": b["own"]-a["own"], "增加敌方漏怪":a["opp"]-b["opp"],
            "己王少失血":b["hurt"]-a["hurt"], "敌王多失血":a["inflict"]-b["inflict"],
            "缩短战斗秒":(b["steps"]-a["steps"])/10}


def paired_rows(tests,catalog,cards=False):
    out=[]
    for key,samples in sorted(tests.items()):
        kind,i=key
        row={"类型":dict(guard="守军",send="增援",buff="增益")[kind],
             "名称":catalog[kind][i-1],"对照组":len(samples),"种子数":len({r["seed"] for r in samples})}
        for col in ("减少己方漏怪","增加敌方漏怪","己王少失血","敌王多失血","缩短战斗秒"):
            row[col]=round(mean(r[col] for r in samples),3)
        # Several offers of the same card in one match are correlated.
        byseed=defaultdict(list)
        for r in samples:
            byseed[r["seed"]].append(r["减少己方漏怪"]+r["增加敌方漏怪"])
        effects=[mean(nums) for nums in byseed.values()]
        row["种子均净漏怪收益"]=round(mean(effects),3)
        lo,hi=interval(effects)
        row["收益下界 95%"]=round(lo,3) if len(effects)>1 else None
        row["收益上界 95%"]=round(hi,3) if len(effects)>1 else None
        if not cards:
            cost=sum(r["cost"] for r in samples)
            row["每百金净减漏怪" if kind=="guard" else "每百木净增漏怪"]=round(
                sum(r["减少己方漏怪"]+r["增加敌方漏怪"] for r in samples)*100/cost,3)
        row["样本提示"]="充足" if len(effects)>=30 and (not cards or len(samples)>=200) else "待验证"
        out.append(row)
    # Uniform columns for sortable tables and CSV.
    if not cards:
        for r in out:
            r.setdefault("每百金净减漏怪",None)
            r.setdefault("每百木净增漏怪",None)
    return out


class Totals:
    def __init__(self,catalog,sends):
        self.catalog=catalog
        self.sends=sends
        self.focus=defaultdict(Counter)
        self.units=defaultdict(Counter)
        self.presence=Counter()
        self.reactions=defaultdict(Counter)
        self.elements=defaultdict(Counter)
        self.cards=defaultdict(list)
        self.removed=defaultdict(list)
        self.offers,self.picks=Counter(),Counter()
        self.senders=defaultdict(Counter)

    def add(self,m):
        for w in m["waves"]:
            lanes=w.pop("lanes")
            w["eco"]={k:sum(l[k] for l in lanes)/len(lanes) for k in ECO}
            for j,lane in enumerate(lanes):
                self.offers.update(lane.get("offer",[]))
                if lane.get("buff"):
                    self.picks[lane["buff"]]+=1
                origins={order[1] for order in lane["incoming"] if order[1]}
                if "buff" in lane:
                    group=self.focus[len(origins)]
                    group["lanes"]+=1
                    group["broken"]+=lane["leaks"]>0
                    group["count"]+=len(lane["incoming"])
                    group["breakthrough"]+=sum(order[2] for order in lane["incoming"])
                for order in lane["incoming"]:
                    if len(order)==3 and order[1]:
                        sender=self.senders[(order[0],2-j//4,order[1])]
                        sender["n"]+=1
                        sender["leaks"]+=int(order[2])
                        sender["cross"]+=order[1]!=j%4+1
                if lane["board"]:
                    for u in set(item[1] for item in lane["board"]):
                        self.presence["guard",u]+=1
                for u in set(item[0] for item in lane["incoming"]):
                    self.presence["send",u]+=1
        stats=m.pop("stats",{})
        for r in stats.get("units",[]):
            values={k:v for k,v in r.items() if isinstance(v,(int,float)) and k not in ("id","level","element")}
            if r.get("element"):
                self.elements[r["kind"],r["element"]].update(values)
            if r["kind"] in ("guard","send"):
                self.units[r["kind"],r["id"],r["level"]].update(values)
        for r in stats.get("reactions",[]):
            self.reactions[r["id"]].update(r)
        for r in m.pop("removals"):
            self.removed[r["kind"],r["id"]].append(dict(impact(r["full"],r["less"]),seed=m["seed"],cost=r["cost"]))
        for trial in m.pop("cards"):
            for a in trial["cards"]:
                other=[impact(a,b) for b in trial["cards"] if b["id"]!=a["id"]]
                self.cards["buff",a["id"]].append(dict({k:mean(t[k] for t in other) for k in other[0]},seed=m["seed"]))

    def tables(self, matches):
        cat=self.catalog
        lanes=sum(m["wave"] for m in matches)*8
        tables={}
        for kind,label in (("guard","守军"),("send","发兵")):
            money="每百金伤害" if kind=="guard" else "每百木伤害"
            rows=[]
            for i,name in enumerate(cat[kind],1):
                bylevel=[(lv,r) for (k,u,lv),r in sorted(self.units.items()) if k==kind and i==u]
                combined=sum((r for _,r in bylevel),Counter())
                for level,r in [("合计",combined)]+(bylevel if kind=="guard" else []):
                    row={"名称":name,"等级":level,"路线出场率":pct(self.presence[kind,i],lanes) if level=="合计" else None}
                    if kind=="send":
                        cost,inc=self.sends[i-1]
                        row.update(每次耗木=cost,每次增收=inc,每百木增收=round(100*inc/cost,2))
                    if self.units:
                        row.update(contributions(r))
                        row[money]=round(r["damage"]*100/r["cost"],2) if r["cost"] else None
                        if kind=="send":
                            row.update(突破率=pct(r["leaks"],r["count"]),王座伤害=round(r["kingDamage"],1),
                                       超时罚伤=r["timeoutDamage"])
                    else:
                        row["战斗明细"]="此版本未采集"
                    rows.append(row)
            tables[label]=rows
        if self.senders:
            tables["发兵来源"]=[{"兵种":cat["send"][i-1],"发兵方":SIDES[side],"发兵路":lane,
                              "数量":s["n"],"跨路数":s["cross"],"突破率":pct(s["leaks"],s["n"])}
                             for (i,side,lane),s in sorted(self.senders.items())]
        if self.focus:
            tables["发兵集火"]=[{"进攻路数":i,"目标路线样本":s["lanes"],
                               "平均增援":round(s["count"]/s["lanes"],2),
                               "漏线率":pct(s["broken"],s["lanes"]),
                               "增援突破率":pct(s["breakthrough"],s["count"])}
                              for i,s in sorted(self.focus.items())]
        if self.elements:
            tables["元素"]=[{"阵营":{"guard":"守军","creep":"波怪","send":"增援"}[kind],
                             "元素":cat["element"][i-1],**contributions(r)}
                            for (kind,i),r in sorted(self.elements.items())]
        if self.reactions:
            tables["元素反应"]=[{"反应":cat["reaction"][i-1],"次数":r["count"],
                "每局触发":round(r["count"]/len(matches),1),"额外伤害":round(r["damage"],1),
                "每次伤害":round(r["damage"]/r["count"],2) if r["count"] else None,
                "控制秒":round(r["control"],1)} for i,r in sorted(self.reactions.items())]
        if self.offers:
            tables["增益"]=[{"增益":name,"类型":"进攻" if i<=6 else "防守","出现":self.offers[i],
                             "出现率":pct(self.offers[i],lanes),"选择":self.picks[i],
                             "出现后选择率":pct(self.picks[i],self.offers[i])}
                            for i,name in enumerate(cat["buff"],1)]
        if self.removed:
            tables["兵种对照"]=paired_rows(self.removed,cat)
        if self.cards:
            tables["增益对照"]=paired_rows(self.cards,cat,True)
        return tables


def aggregate(paths,source,name,changes=None):
    lua=source.vm()
    if changes:
        apply(lua,changes)
    defs=lua.eval("require('tlt_defs').sends")
    totals=Totals(source.catalog,[(defs[i].cost,defs[i].income) for i in range(1,len(defs)+1)])
    matches,rows=[],[]
    for f in paths:
        m=read(f)
        rows.append(match_row(m))
        totals.add(m)
        matches.append(m)
    waves,eco,kings,combos=wave_rows(matches,source.catalog)
    tables={"王座":kings,**totals.tables(matches)}
    if combos:
        tables["元素组合"]=combos
    return {"name":name,"version":source.version,"hash":source.hash,"n":len(matches),
            "summary":summary(matches,len(source.catalog["creep"])),"alerts":[],"waves":waves,
            "economy":eco,"tables":tables,"matches":rows,"replayLinkTemplate":"replays/INDEX/SEED.html"},matches


def strategy_rows(paths):
    groups=defaultdict(list)
    for f in paths:
        m=read(f)
        side=m["side"]
        won=1 if m["winner"]==side else .5 if m["winner"]==0 else 0
        own,opp=(m["first"],m["second"]) if side==1 else (m["second"],m["first"])
        selected=[lane for i,lane in enumerate(m["waves"][-1]["lanes"])
                  if i//4==side-1 and m["lane"] in (0,i%4+1)]
        groups[m["strategy"],bool(m["lane"])].append({"seed":m["seed"],"胜分":won,
            "本方漏怪":own,"对方漏怪":opp,"终局收入":mean(l["income"] for l in selected),
            "王座失血":sum(w["teams"][side-1]["hurt"] for w in m["waves"]),
            "对王伤害":sum(w["teams"][2-side]["hurt"] for w in m["waves"]),
            "预计分钟":m["prep"]/60+m["ticks"]/600})
    rows=[]
    for (key,single),g in groups.items():
        scores=defaultdict(list)
        for r in g:
            scores[r["seed"]].append(r["胜分"])
        if not all(len(z)==2 for z in scores.values()):
            raise ValueError("换边样本不完整")
        lo,hi=interval([mean(z)*100 for z in scores.values()])
        rows.append({"打法":STRATEGIES[key],"模式":"单路轮换" if single else "四路协同","换边组":len(scores),
                     "胜率":pct(sum(r["胜分"]==1 for r in g),len(g)),
                     "平局率":pct(sum(r["胜分"]==.5 for r in g),len(g)),
                     "折算得分率":pct(sum(r["胜分"] for r in g),len(g)),
                     "得分下界 95%":round(max(0,lo),2) if len(scores)>1 else None,
                     "得分上界 95%":round(min(100,hi),2) if len(scores)>1 else None,
                     "样本提示":"待验证" if len(scores)<30 else "充足",
                     **{k:avg(g,k) for k in ("本方漏怪","对方漏怪","终局收入","王座失血","对王伤害","预计分钟")}})
    return rows
