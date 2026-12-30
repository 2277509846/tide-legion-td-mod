"""Per-seed views for the dashboard and standalone, portable offline replays."""
import json
from pathlib import Path

from .analysis import ROLES, match_row


def _label(index):
    return "甲乙"[index // 4] + str(index % 4 + 1) + "路"


def _pair(w, catalog):
    if w.get("pair"):
        return " + ".join(catalog["element"][int(i)-1] for i in w["pair"].split("-"))
    return "—"


def _composition(w):
    return "  ".join(f"{name} {w['roles'][key]['n']}（漏 {w['roles'][key]['leaks']}）"
                     for key, name in ROLES.items() if key in w["roles"])


def _orders(w, catalog):
    """The simulation records inbound orders. Reconstruct outgoing orders only
    when the sender is known, never infer it from the receiving lane."""
    inbound, outbound = [[] for _ in w["lanes"]], [[] for _ in w["lanes"]]
    for i, lane in enumerate(w["lanes"]):
        for order in lane["incoming"]:
            kind, origin, leaked = (order + [None, None])[:3]
            desc = catalog["send"][kind-1] + ("（漏）" if leaked else "")
            if not origin:
                inbound[i].append("来源未知 " + desc)
                continue
            j = (1 - i // 4) * 4 + origin - 1
            tag = "跨路 " if i % 4 != j % 4 else ""
            inbound[i].append(tag + _label(j) + " " + desc)
            outbound[j].append(tag + _label(i) + " " + desc)
    return inbound, outbound


def detail(m, catalog):
    waves, lanes = [], []
    for w in m["waves"]:
        row = {"波次": w["wave"], "名称": catalog["creep"][w["wave"]-1],
               "元素": _pair(w, catalog), "战斗秒": w["steps"]/10, "漏怪": w["leaks"],
               "出怪": w["enemies"], "漏线路数": w["broken"], "超时": "是" if w["timeout"] else "否"}
        for side, t in zip("甲乙", w["teams"]):
            row.update({side+"方漏怪": t["leaks"], side+"方失血": t["hurt"],
                        side+"方回血前王血": f"{t['hp']} / {t['maxhp']}", side+"方回血": t["heal"],
                        side+"方命攻回等级": " / ".join(map(str, t["levels"])), side+"方王座投入": t["kingCost"]})
        row["全场来敌详情"] = _composition(w)
        waves.append(row)
        incoming, outgoing = _orders(w, catalog)
        for i, l in enumerate(w["lanes"]):
            lineup = " · ".join(f"{cell:02}格 {catalog['guard'][uid-1]} #{uid} {'★'*level}"
                                for cell, uid, level in l["board"])
            lanes.append({
                "波次": w["wave"], "路线": _label(i), "漏怪": l["leaks"],
                "增益": catalog["buff"][l["buff"]-1] if l.get("buff") else "—",
                "阵容": lineup or "空", "来袭详情": " · ".join(incoming[i]) or "无",
                "发兵详情": " · ".join(outgoing[i]) or ("无" if catalog["buff"] else "来源未记录"),
                "守军投入": l["invest"], "金币": l["gold"], "木材": l["wood"],
                "每波收入": l["income"], "木产量": l["woodYield"], "工人": l["workers"],
                "科技": l["tech"], "赏金": l["bounty"], "击杀": l["kills"], "支援击杀": l["support"],
                "候选增益": " · ".join(catalog["buff"][j-1] for j in l.get("offer", [])) or "—",
            })
    return {"waves": waves, "lanes": lanes}


_FIELDS = "leaks buff gold wood income woodYield workers tech invest bounty kills support offer incoming".split()


def _compact(m, catalog, name):
    # One copy of the labels per file. Store 30 board slots as integers (unit
    # ID * 10 + level) and drop trailing zeros, rather than repeating names.
    waves = []
    for w in m["waves"]:
        lanes = []
        for lane in w["lanes"]:
            board = [0] * 30
            for cell, uid, level in lane["board"]:
                board[cell-1] = uid * 10 + level
            while board and not board[-1]:
                board.pop()
            lanes.append([lane.get(key) for key in _FIELDS] + [board])
        waves.append({"name": catalog["creep"][w["wave"]-1], "pair": _pair(w, catalog),
                      "seconds": w["steps"]/10, "timeout": w["timeout"], "roles": _composition(w),
                      "teams": w["teams"], "lanes": lanes})
    return {"name": name, "catalog": {k: catalog[k] for k in ("buff", "guard", "send")},
            "match": match_row(m), "fields": _FIELDS+["board"], "waves": waves}


def write(path: Path, m, catalog, name: str) -> None:
    data = json.dumps(_compact(m, catalog, name), ensure_ascii=False, allow_nan=False, separators=(",", ":"))
    page = _PAGE.replace("{{data}}", data.replace("<", "\\u003c"))
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(page, encoding="utf-8")


_PAGE = """<!doctype html>
<html lang="zh-CN"><meta charset="UTF-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; base-uri 'none'">
<title>潮汐军团 · 单局复盘</title>
<style>
*{box-sizing:border-box}body{margin:0;background:#f1f5f4;color:#17333e;font:14px/1.55 "Segoe UI","Microsoft YaHei UI",sans-serif;font-variant-numeric:tabular-nums}
header{background:#122d39;color:#fff}main,header div{max-width:1390px;margin:auto;padding:18px}main,.row,section,.split,.stack{display:grid;gap:14px;min-width:0}
h1,h2,p{margin:0}h1{font-size:21px}h2{font-size:16px}header p{color:#b4d7d6;margin-top:4px}
section,article{padding:16px;background:white;border:1px solid #dfe6e5;border-radius:12px;min-width:0}
nav{display:flex;flex-wrap:wrap;gap:6px}a,button{color:#00796b;font:inherit;cursor:pointer;background:#e7f5f1;padding:5px 9px;border:0;border-radius:6px;text-decoration:none;min-width:36px;text-align:center}
a:hover,button:hover{background:#c7e5db}a[aria-current],button[aria-pressed=true]{background:#00796b;color:white}
.row{grid-template-columns:1fr 1fr}.muted,small{color:#587078;font-size:13px}.scroll{overflow-x:auto}
.split{grid-template-columns:minmax(0,1.55fr) minmax(445px,1fr);align-items:start}
table{border-collapse:collapse;min-width:100%;white-space:nowrap;text-align:right;font-size:13px}th,td{padding:6px 7px;border-bottom:1px solid #eaf0ef}
th{font-size:13px;color:#587078}tr.sel,th{background:#edf6f4}tr:hover{background:#f5f8f7}tbody tr{cursor:pointer}
th:first-child,td:first-child{text-align:left}progress{width:100%;height:11px;accent-color:#00796b}article+article progress{accent-color:#b57026}
#board{display:grid;grid-template-columns:repeat(6,1fr);gap:4px;margin-top:8px}
#board span{border:1px dashed #dfe6e5;border-radius:6px;min-height:55px;padding:3px;text-align:center;background:#f7fbfa;font-size:12px;line-height:1.35;color:#81989e}
#board b{display:block;color:#17333e;font-size:13px;font-weight:500}#board .occupied{border:1px solid #b9ddd4;background:#e7f5f1;color:#976123}
article p{margin-top:7px}.warning{color:#ab4827;font-weight:600}
@media(max-width:1200px){.split{grid-template-columns:minmax(0,1fr)}.stack{grid-template-columns:1fr 1fr}}
@media(max-width:820px){main,section,article{padding:10px}.row,.stack{grid-template-columns:1fr}main,.row,section{gap:10px}#board b{font-size:12px}}
</style>
<header><div><h1 id="title"></h1><p id="result"></p></div></header>
<main>
<section><nav id="waves" aria-label="选择波次"></nav><h2 id="wave"></h2><p class="muted" id="roles"></p></section>
<div id="kings" class="row"></div>
<div class="split">
<section><h2>八路战况</h2><div class="scroll"><table><thead><tr id="columns"></tr></thead><tbody id="lanes"></tbody></table></div>
<p class="muted">选择一路查看布阵和增援。金币与木材为开战前余额，赏金和击杀按本波结算。</p></section>
<div class="stack">
<article><h2 id="owner"></h2><p class="muted">第一排面向来敌，格号从左至右递增。</p><div id="board"></div></article>
<article id="orders"></article>
</div></div>
</main><noscript>请启用 JavaScript 查看单局复盘。</noscript>
<script id="data" type="application/json">{{data}}</script>
<script>
"use strict";
const $=id=>document.getElementById(id), d=JSON.parse($("data").textContent), m=d.match, c=d.catalog;
function add(parent,tag,text,cls){
  const item=document.createElement(tag);
  item.textContent=text;
  if(cls)item.className=cls;
  parent.append(item);
  return item;
}
const label=i=>"甲乙"[Math.floor(i/4)]+(i%4+1)+"路";
const buff=id=>c.buff[id-1]||"—";
const outcome=m.胜方==="平局"?"平局":m.胜方+"方获胜 · "+m.决胜+"决胜";
document.title=$("title").textContent="潮汐军团 · 种子 "+m.种子+"　"+d.name;
$("result").textContent=outcome+"　|　甲方漏怪 "+m.甲方漏怪+" · 乙方 "+m.乙方漏怪+
  "　|　预计 "+m.预计分钟+" 分钟 · 纯战斗 "+m.战斗分钟+" 分钟";
const tabs=d.waves.map((w,i)=>{
  const a=add($("waves"),"a",i+1); a.href="#"+(i+1); a.title=w.name; return a;
});
for(const k of "路线 漏怪 增益 击杀 支援 赏金 金币 木材 金收入 木产量 工人 科技 守军投入".split(" "))add($("columns"),"th",k);
let index,selected;
function show(){
  index=Number(location.hash.slice(1))-1;
  if(!Number.isInteger(index)||!d.waves[index])index=0;
  const w=d.waves[index];
  tabs.forEach((a,i)=>i===index?a.setAttribute("aria-current","step"):a.removeAttribute("aria-current"));
  $("wave").textContent="第 "+(index+1)+" 波 · "+w.name+"　"+w.pair+"　"+w.seconds+" 秒"+(w.timeout?" · 超时":"");
  $("roles").textContent="全场来敌　"+w.roles;
  $("kings").replaceChildren();
  w.teams.forEach((t,i)=>{
    const box=add($("kings"),"article","");
    add(box,"h2","甲乙"[i]+"方王座 · 回血前 "+t.hp+" / "+t.maxhp+"　漏怪 "+t.leaks);
    const bar=add(box,"progress",""); bar.max=t.maxhp; bar.value=t.hp;
    add(box,"p","失血 "+t.hurt+"　波后回复 "+t.heal+"　累计投入 "+t.kingCost+" 木");
    add(box,"p","生命、攻击、回复等级　"+t.levels.join(" / "),"muted");
  });
  const lanes=w.lanes.map(values=>Object.fromEntries(d.fields.map((key,j)=>[key,values[j]])));
  if(selected==null)selected=lanes.findIndex(l=>l.leaks===Math.max(...lanes.map(a=>a.leaks)));
  $("lanes").replaceChildren();
  lanes.forEach((l,i)=>{
    const tr=add($("lanes"),"tr","");
    add(add(tr,"td",""),"button",label(i));
    add(tr,"td",l.leaks,l.leaks?"warning":"");
    for(const v of [buff(l.buff),l.kills,l.support,l.bounty,l.gold,l.wood,l.income,l.woodYield,l.workers,l.tech,l.invest])add(tr,"td",v);
    tr.onclick=()=>choose(i,lanes);
  });
  choose(selected,lanes);
}
function choose(i,lanes){
  selected=i;
  const lane=lanes[i];
  [...$("lanes").children].forEach((tr,n)=>{
    tr.classList.toggle("sel",n===i);
    tr.querySelector("button").setAttribute("aria-pressed",String(n===i));
  });
  $("owner").textContent=label(i)+" · 开战布阵";
  $("board").replaceChildren();
  for(let j=0;j<30;j++){
    const v=lane.board[j],id=Math.floor(v/10);
    const tile=add($("board"),"span",j+1,v?"occupied":"");
    if(v){add(tile,"b",c.guard[id-1]);tile.append("★".repeat(v%10));tile.title="兵种 #"+id+" · "+v%10+" 级";}
  }
  const box=$("orders");box.replaceChildren();
  add(box,"h2",label(i)+" · "+buff(lane.buff));
  if(lane.offer)add(box,"p","候选　"+lane.offer.map(buff).join(" · "),"muted");
  const incoming=[],outgoing=[];
  lanes.forEach((l,n)=>l.incoming.forEach(([id,origin,leaked])=>{
    const sender=origin?(1-Math.floor(n/4))*4+origin-1:-1;
    const unit=(origin&&origin!==n%4+1?"跨路 ":"")+c.send[id-1]+(leaked?"（漏）":"");
    if(n===i)incoming.push((origin?label(sender):"未知来源")+" "+unit);
    if(sender===i)outgoing.push(label(n)+" "+unit);
  }));
  add(box,"p","来袭增援　"+(incoming.join(" · ")||"无"));
  add(box,"p","派往敌路　"+(outgoing.join(" · ")||(c.buff.length?"无":"来源未记录")));
  add(box,"p","标记“漏”的增援已突破接收方路线，或在超时结算时仍存活。","muted");
}
window.addEventListener("hashchange",show);show();
</script></html>"""
