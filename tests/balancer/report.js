(() => {
"use strict";
const $ = id => document.getElementById(id);
const data = JSON.parse($("source").textContent);
$("source").remove();
document.title = data.title || document.title;
$("generated").textContent = data.time || "";
const esc = v => String(v ?? "").replace(/[&<>"']/g, c => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
const numeric = v => typeof v === "number" && Number.isFinite(v);
const fmt = v => v == null ? "—" : numeric(v) ? v.toLocaleString("zh-CN",{maximumFractionDigits:3})
               : typeof v === "object" ? JSON.stringify(v) : String(v);
const pct = key => /(率|占比|百分比)$/.test(key);
const show = (key, v) => esc(fmt(v)) + (pct(key) && numeric(v) ? "%" : "");
const vals = rows => Array.isArray(rows) ? rows : [];
const columns = rows => [...new Set(rows.flatMap(r => Object.keys(r)))];
const tag = (v,t) => `<span class="badge ${t}">${esc(v)}</span>`;
const empty = msg => `<p class="empty">${esc(msg)}</p>`;
const iconPaths = {
  总览:"M3 3h7v7H3zM14 3h7v7h-7zM3 14h7v7H3zM14 14h7v7h-7z",
  波次难度:"M3 5v15h18M5 14l5-5 4 4 7-9",
  王座:"M3 6l5 5 4-8 4 8 5-5-2 11H5zM5 21h14",
  经济:"M20 6c0 4-16 4-16 0s16-4 16 0v12c0 4-16 4-16 0V6m0 6c0 4 16 4 16 0",
  守军:"M12 3l8 3v6c0 4-4 8-8 10-4-2-8-6-8-10V6zM12 7v10M8 11h8",
  发兵:"M4 20l5-5M5 12l7 7M7 14L17 4l4-1-1 4-10 10",
  元素:"M13 2c2 9-6 6-3 13 2 0 4-2 5-6 8 6 4 13-3 13-8 0-11-8-4-14-1 5 4-2 5-6z",
  增益:"M12 2l3 6 7 1-5 5 1 7-6-3-6 3 1-7-5-5 7-1z",
  策略:"M3 21V4m0 1c7-6 9 5 17-1v10c-8 6-10-5-17 1",
  版本差异:"M3 7h16l-4-4m4 14H3l4 4M19 7l-4 4M3 17l4-4",
  参数试算:"M3 7h6m4 0h8M3 17h12m4 0h2M9 4h4v6H9zM15 14h4v6h-4z",
  单局复盘:"M4 6v5h5M4 11a8 8 0 1 1 1 6M12 8v5l3 2",
  表格:"M3 4h18v16H3zM3 10h18M3 15h18M9 10v10",
  预计时长:"M21 12a9 9 0 1 1-18 0 9 9 0 0 1 18 0M12 7v6l4 1",
  提前决胜率:"M14 2L4 14h6v8l10-12h-6z",
  下载:"M12 3v12m-5-5l5 5 5-5M4 15v5h16v-5",
};
const icon = name => `<svg aria-hidden="true" viewBox="0 0 24 24" fill="none" width="17" height="17" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round" stroke-linecap="round"><path d="${iconPaths[name] || iconPaths.表格}"/></svg>`;
const datasets = data.datasets;
const basePages = ["总览","波次难度","王座","经济","守军","发兵","元素","增益","策略","版本差异","参数试算","单局复盘"];
const tablePage = t => {
  if (/王座/.test(t)) return "王座";
  if (/发兵|增援/.test(t)) return "发兵";
  if (/兵种|守军/.test(t)) return "守军";
  if (/反应|元素/.test(t)) return "元素";
  if (/增益/.test(t)) return "增益";
  if (/策略/.test(t)) return "策略";
  if (/版本|置信区间/.test(t)) return "版本差异";
  if (/参数/.test(t)) return "参数试算";
  if (/经济/.test(t)) return "经济";
  return t;
};
const names = [...new Set(datasets.flatMap(d => Object.keys(d.tables || {})))];
const pages = [...new Set([...basePages, ...names.map(tablePage)])];
const label = d => [d.name, d.version && !String(d.name).includes(d.version) ? "v"+String(d.version).replace(/^v/,"") : ""].filter(Boolean).join(" · ");
const option = (k, v, selected) => `<option value="${esc(k)}"${selected ? " selected" : ""}>${esc(v)}</option>`;
$("dataset").innerHTML = datasets.map((d,i) => option(i,label(d))).join("");
$("export").innerHTML = icon("下载")+"导出 JSON";
const nav = $("navigation"), main = $("view"), tip = $("tooltip");
let id = 0, compare = -1, page = "总览", seed = null, wave = null;
let chartKey = "", tableJobs = [], graphJob = null;
const current = () => datasets[id];
const ref = () => datasets[compare];
function change(index) {
  id = index;
  const c = current().compareIndex;
  compare = c === null ? -1 : c ?? (id === 0 ? datasets.length-1 : 0);
  if (!ref() || id === compare) compare = -1;
  $("dataset").value = String(id);
  $("compare").innerHTML = option(-1,"关闭对照",compare < 0) +
    datasets.map((d,i) => i === id ? "" : option(i,label(d),i===compare)).join("");
  $("compare-label").hidden = datasets.length < 2;
}
$("dataset").onchange = e => { change(+e.target.value); render(); };
$("compare").onchange = e => { compare = +e.target.value; render(); };
function go(next, newWave = null, newSeed = null) {
  if (next !== page) chartKey = "";
  page = next;
  wave = newWave;
  seed = newSeed;
  render();
  window.scrollTo(0,0);
}
function download(name, content, type) {
  const link = document.createElement("a");
  link.href = URL.createObjectURL(new Blob([content],{type}));
  link.download = name.replace(/[\\/:*?"<>|]/g,"_");
  document.body.appendChild(link);
  link.click();
  link.remove();
  setTimeout(() => URL.revokeObjectURL(link.href), 30000);
}
$("export").onclick = () => download("潮汐军团-平衡报告.json",JSON.stringify(data),"application/json");
function csvCell(v) {
  let raw = v == null ? "" : typeof v === "object" ? JSON.stringify(v) : String(v);
  if (typeof v === "string" && /^\s*[=+\-@]/.test(raw)) raw = "'"+raw;
  return '"'+raw.replace(/"/g,'""')+'"';
}
function saveCsv(title, keys, rows) {
  const header = keys.map(csvCell).join(",");
  const body = rows.map(r => keys.map(k => csvCell(r[k])).join(","));
  download(current().name+"-"+title+".csv", "\ufeff"+[header,...body].join("\r\n"), "text/csv;charset=utf-8");
}

// Tables share one renderer, including historical versions with missing fields.
function table(title, rows, {hint="", fallback="暂无可用数据", filterWave=false}={}) {
  const records = vals(rows);
  const n = tableJobs.length, keys = columns(records), titleHtml = esc(title);
  const head = `<h2>${titleHtml}<small>${records.length} 条</small></h2>`;
  if (!records.length) return `<section class="box">${head}${empty(fallback)}</section>`;
  const numerics = new Set(keys.filter(k => records.some(r => numeric(r[k])) && records.every(r=>r[k]==null || numeric(r[k]))));
  const control = `<div class="actions">
    ${filterWave && wave != null ? '<button data-clear="1" class="outline">第 '+esc(wave)+' 波 ×</button>' : ""}
    <input type="search" placeholder="筛选表格" aria-label="筛选${titleHtml}">
    <button class="outline" data-csv title="导出当前筛选结果">${icon("下载")}CSV</button></div>`;
  tableJobs.push(() => {
    const section = $("table-"+n);
    const scroll = section.querySelector(".scroll"), tail = section.querySelector(".foot");
    let query = "", sortKey = "", dir = 1, cur = 0, shown = [];
    const size = 20;
    function draw() {
      shown = records.filter(r => (!filterWave || wave == null || r.波次 === wave) &&
        (!query || Object.values(r).some(v => String(v ?? "").toLowerCase().includes(query))));
      if (sortKey) shown.sort((a,b) => {
        const x = a[sortKey], y = b[sortKey];
        if (x == null || y == null) return Number(x==null)-Number(y==null);
        return dir * (numerics.has(sortKey) ? x-y : String(x).localeCompare(String(y),"zh-CN",{numeric:true}));
      });
      const total = Math.ceil(shown.length/size);
      const headers = keys.map((k,i) => {
        const active = sortKey === k;
        const attr = active ? ' aria-sort="'+(dir>0 ? 'ascending' : 'descending')+'"' : "";
        return `<th class="${numerics.has(k)?"num":""}"${attr}><button data-order="${i}">${esc(k)}<span>${active ? (dir>0?"↑":"↓") : "↕"}</span></button></th>`;
      }).join("");
      const body = shown.slice(cur*size, (cur+1)*size).map(row => {
        const cells = keys.map(k => {
          const v = row[k], out = show(["对照","当前","95% 下界","95% 上界"].includes(k) && row.指标 ? row.指标 : k,v);
          let text = out;
          if (k==="方案" && page==="参数试算") text=`<button class="link" data-set="${datasets.findIndex(d=>d.name===v)}">${out}</button>`;
          if (numeric(v) && k === "种子") text = `<button class="link" data-seed="${v}" data-related="${esc(row.波次)}">${v}</button>`;
          if (numeric(v) && k === "波次") text = `<button class="link" data-wave="${v}" data-group="${esc(row.方案)}">${out}</button>`;
          if (k === "级别") text = tag(v,v==="警告" ? "warn" : v==="提示" ? "minor" : "");
          const klass = numerics.has(k) ? "num" : (/说明|阵容|详情|建议/.test(k) || String(v).length>30) ? "prose" : "";
          return `<td class="${klass}">${text}</td>`;
        }).join("");
        const active = (wave!=null && row.波次===wave) || (seed!=null && row.种子===seed);
        return `<tr${active?' class="active"':''}>${cells}</tr>`;
      }).join("");
      scroll.innerHTML = `<table aria-label="${titleHtml}"><thead><tr>${headers}</tr></thead><tbody>${body}</tbody></table>`;
      scroll.scrollTop = 0;
      tail.innerHTML = `<span>${shown.length ? cur*size+1+"–"+Math.min((cur+1)*size,shown.length)+" / "+shown.length+" 条" : "没有匹配的数据"}</span>
       ${total>1 ? '<div class="actions"><button data-offset="-1" '+(cur<1?"disabled":"")+'>上一页</button>'+ (cur+1)+' / '+total+'<button data-offset="1" '+(cur>=total-1?"disabled":"")+'>下一页</button></div>' : ""}`;
    }
    section.querySelector("input").oninput = e => { query = e.target.value.trim().toLowerCase(); cur=0; draw(); };
    section.onclick = e => {
      const el = e.target.closest("button");
      if (!el) return;
      const a = el.dataset;
      if ("csv" in a) saveCsv(title,keys,shown);
      if ("order" in a) {
        const key = keys[+a.order];
        dir = key===sortKey ? -dir : numerics.has(key) ? -1 : 1;
        sortKey = key; cur=0; draw();
      }
      if ("offset" in a) {cur+=Number(a.offset); draw();}
    };
    draw();
  });
  return `<section class="box" id="table-${n}"><div class="row">${head}${control}</div>
    ${hint ? '<p class="tip">'+esc(hint)+'</p>' : ""}<div class="scroll"></div><div class="foot"></div></section>`;
}


// Draw directly in CSS pixels, reflowing tick labels on narrow windows.
function graph(title, source, options, unitMap={}, bars=false) {
  const rows = vals(current()[source]);
  const available = options.filter(k=>rows.some(r=>numeric(r[k])));
  if (!available.length) return "";
  if (!available.includes(chartKey)) chartKey=available[0];
  const key = chartKey;
  const reference = vals(ref()?.[source]);
  const pairs = rows.map(r=>reference.find(b=>b.波次===r.波次)?.[key]);
  const other = pairs.some(numeric);
  const unit = pct(key) ? "%" : unitMap[key] || "";
  const text = n => esc(fmt(n)) + (numeric(n) ? unit : "");
  graphJob = () => {
    const holder = $("graph");
    const width = holder.clientWidth, height = holder.clientHeight;
    const max = Math.max(1,...rows.map(r=>r[key]).filter(numeric),...pairs.filter(numeric));
    const scale = 10**Math.floor(Math.log10(max/4));
    const step = Math.ceil(max/4/scale)*scale;
    const high = pct(key) && max>80 ? 100 : step*4;
    const left = 14+(fmt(high)+unit).length*7;
    const bottom = height-23, plot = bottom-10, span = (width-left-8)/rows.length;
    const x = i=>left+(i+.5)*span, y=v=>bottom-plot*v/high;
    const svg = [`<defs><linearGradient id="wash" x1="0" x2="0" y1="0" y2="1"><stop stop-color="#28a78e" stop-opacity=".23"/><stop offset="1" stop-color="#28a78e" stop-opacity="0"/></linearGradient></defs>`];
    for(let t=0;t<=4;t++) {
      const amount = high*t/4;
      svg.push(`<path d="M${left} ${y(amount)}H${width-8}" fill="none" stroke="#dfe7e6" stroke-dasharray="3 3"/><text text-anchor="end" x="${left-9}" y="${y(amount)+4}">${text(amount)}</text>`);
    }
    const values = rows.map(r=>r[key]);
    const line = points=>points.map((v,i)=>numeric(v)?(i && numeric(points[i-1])?"L":"M")+x(i)+" "+y(v):"").join("");
    const dot = (i,v,fill,radius)=>`<circle cx="${x(i)}" cy="${y(v)}" r="${radius}" stroke="#fff" stroke-width="1.4" fill="${fill}"/>`;
    if (bars) {
      values.forEach((v,i)=>{if(numeric(v)) svg.push(`<rect x="${x(i)-span*.3}" y="${y(v)}" width="${span*.6}" height="${bottom-y(v)}" rx="2" fill="#208d7f"/>`);});
    } else {
      if(values.every(numeric)) svg.push(`<path d="${line(values)} V${bottom}H${x(0)}Z" fill="url(#wash)"/>`);
      svg.push(`<path d="${line(values)}" fill="none" stroke="#00796b" stroke-linejoin="round" stroke-width="2.6"/>`);
    }
    if (other) svg.push(`<path d="${line(pairs)}" fill="none" stroke="#b57026" stroke-dasharray="5 5" stroke-width="1.8"/>`);
    rows.forEach((r,i)=>{
      const v=values[i], c=pairs[i], active = wave===r.波次;
      if(active) svg.push(`<rect x="${x(i)-span/2}" y="5" width="${span}" height="${plot+6}" fill="#168e7918"/>`);
      if (!bars && numeric(v)) svg.push(dot(i,v,"#00796b",active?5:3.5));
      if (other && numeric(c) && c!==v) svg.push(dot(i,c,"#b57026",3));
      if (span>21 || !(i%2)) svg.push(`<text x="${x(i)}" y="${height-4}" text-anchor="middle">${esc(r.波次)}</text>`);
      svg.push(`<rect class="point" tabindex="0" role="button" data-i="${i}" aria-label="第 ${esc(r.波次)} 波，${esc(key)} ${text(v)}" x="${x(i)-span/2}" y="0" width="${span}" height="${height}"/>`);
    });
    holder.innerHTML = `<svg width="${width}" height="${height}">${svg.join("")}</svg>`;
    holder.querySelectorAll(".point").forEach(el=>{
      const i = +el.dataset.i, r=rows[i], v=values[i], c=pairs[i];
      const display = e=>{
        const rect = el.getBoundingClientRect();
        tip.innerHTML = `<strong>第 ${esc(r.波次)} 波　${esc(r.名称)}</strong><br>${esc(key)} · ${text(v)}`+
          (other ? `<br>对照 · ${text(c)}` : "") +
          (numeric(c) && numeric(v) ? `<br>差值 · ${v>c?"+":""}${esc(fmt(v-c))}${pct(key)?" 个百分点":unit}` : "");
        tip.hidden=false;
        tip.style.left=Math.max(8,Math.min((e.clientX||rect.x)+16,innerWidth-tip.offsetWidth-10))+"px";
        tip.style.top=Math.max(8,Math.min((e.clientY||rect.y)+8,innerHeight-tip.offsetHeight-10))+"px";
      };
      el.onmousemove=el.onfocus=display;
      el.onmouseleave=el.onblur=()=>tip.hidden=true;
      el.onclick=()=>go(page==="总览"?"波次难度":page,r.波次);
      el.onkeydown=e=>{if(e.key==="Enter"||e.key===" ") {e.preventDefault(); el.onclick();}};
    });
    $("chart-key").onchange=e=>{chartKey=e.target.value; render();};
  };
  return `<section class="box"><div class="row"><h2>${esc(title)}</h2><select aria-label="图表指标" id="chart-key">${available.map(k=>option(k,k=== "漏线率"?"漏怪路线占比":k,k===key)).join("")}</select></div>
    <div class="legend"><span><i class="line"></i>${esc(label(current()))}</span>${other?'<span><i class="line other"></i>'+esc(label(ref()))+'</span>':""}</div>
    <div class="graph" id="graph"></div><div class="tip">横轴为波次，点击查看单波明细。${key==="漏线率"?"每条路线有漏怪即计入。":key==="漏怪率"?"统计漏出的怪物占全部来敌的比例。":""}</div></section>`;
}
const waveChart = () => graph("逐波难度","waves",["漏线率","漏怪率","战斗秒","超时率","王座失血","受击率","近战漏怪率","远程漏怪率","首领漏怪率","增援漏怪率","近战","远程","首领","增援"],{"战斗秒":"s"});
window.addEventListener("resize",()=>{tip.hidden=true; if(graphJob) graphJob();});
function overview() {
  const d=current(), s=d.summary||{};
  const specs = [
    ["预计时长","预计时长","分钟","含完整准备时间"],
    ["漏怪中位数","守军","只","双方累计漏怪"],
    ["提前决胜率","提前决胜率","%","第 20 波前决出胜负"],
    ["首方胜率","策略","%","甲方获胜局数占比"],
  ];
  const cards=specs.map(([k,ico,unit,hint])=>{
    const v=s[k], c=ref()?.summary?.[k];
    const diff=numeric(c) && numeric(v) ? (v===c ? " · 持平" : ` · <span class="delta">${v>c?"+":""}${esc(fmt(v-c))}${pct(k)?" 个百分点":""}</span>`) : "";
    return `<article class="metric"><div class="label" title="${hint}">${icon(ico)}${k}</div><div class="value">${esc(fmt(v))}<small>${numeric(v)?unit:""}</small></div><p>${diff ? "对照 "+show(k,c)+diff : hint}</p></article>`;
  }).join("");
  const count=(n)=>d.n && numeric(n) ? fmt(Math.round(10000*n/d.n)/100)+"%" : "—";
  const outcomes=[["击破决胜",s.击破决胜,"#bb6038"],["血量决胜",s.血量决胜,"#cc973d"],["漏怪决胜",s.漏怪决胜,"#0b8577"],["平局",numeric(s.平局率)?Math.round(s.平局率*d.n/100):null,"#92a7af"]];
  const stack=outcomes.map(([,v,c])=>numeric(v)&&v>0 ? `<span style="background:${c};flex:${v}"></span>`:"").join("");
  const panel=`<section class="box outcome"><div class="row"><h2>胜负判定</h2><small>共 ${esc(d.n)} 局</small></div>
    <div class="segment">${stack}</div>${outcomes.map(([k,v,c])=>`<div class="row"><span><i class="dot" style="background:${c}"></i>${k}</span><strong>${esc(fmt(v))}<small>${count(v)}</small></strong></div>`).join("")}
    <hr>${["战斗时长","超时率","打到末波","王座无损局"].map(k=>`<div class="row"><span>${k}</span><b>${show(k,s[k])}${k==="战斗时长"?" 分钟":pct(k)?"":" 局"}</b></div>`).join("")}</section>`;
  const alerts=vals(d.alerts).slice().sort((a,b)=>Number(b.级别==="警告")-Number(a.级别==="警告"));
  const peak=vals(d.waves).filter(w=>numeric(w.漏线率)).sort((a,b)=>b.漏线率-a.漏线率)[0];
  const warnings=alerts.filter(r=>r.级别==="警告").length;
  const note = peak && peak.漏线率>0 ? `<span>漏怪路线占比最高的是 <button class="link" data-wave="${esc(peak.波次)}">第 ${esc(peak.波次)} 波</button> · ${esc(peak.名称)}，达到 <strong>${show("漏线率",peak.漏线率)}</strong>。</span>` : "";
  const insight = note || alerts.length ? `<div class="context row">${note}${alerts.length?'<button id="show-alerts">'+tag(warnings+" 条警告",warnings?"warn":"")+'其余 '+(alerts.length-warnings)+' 条提醒 ↓</button>':""}</div>` : "";
  return `<div class="cards">${cards}</div>${insight}<div class="split">${waveChart()}${panel}</div>`+
    table("平衡提醒",alerts,{fallback:"本次测试没有触发提醒。",hint:"点击波次查看本波明细，点击种子复盘单局。比例差异按百分点计算。"});
}
function replay() {
  const d=current(), matches=vals(d.matches);
  const embedded=data.replays || {};
  const available=Object.keys(embedded).filter(k=>k.startsWith(id+"/")).map(k=>Number(k.split("/")[1]));
  if(seed==null) seed=available[0] ?? matches[0]?.种子;
  let html="";
  if(seed!=null) {
    const entry=embedded[id+"/"+seed];
    const file = d.replayLinkTemplate==="replays/INDEX/SEED.html" && Number.isSafeInteger(seed) && matches.some(m=>m.种子===seed);
    const board = file ? `<a href="replays/${id}/${seed}.html${wave?"#"+Number(wave):""}">打开战术板${wave?" · 第 "+Number(wave)+" 波":""}</a>` : "";
    const title="种子 "+seed, select=matches.map(m=>option(m.种子,"种子 "+m.种子+(embedded[id+"/"+m.种子]?" · 内嵌":""),m.种子===seed));
    if(!matches.some(r=>r.种子===seed)) select.push(option(seed,title,true));
    html+=`<div class="row"><div class="actions"><select aria-label="复盘种子" id="seed">${select.join("")}</select>${board}</div><small>${available.length} 局内嵌复盘</small></div>`;
    if(entry) {
      html+=table(title+" · 逐波结果",entry.waves,{filterWave:true,hint:"点击波次，筛选同一波的双方阵容。"});
      html+=table(title+" · 八路阵容",entry.lanes,{filterWave:true});
    } else {
      html+=`<section class="box"><h2>${esc(title)}</h2><p class="tip">${file?"使用上方战术板链接查看阵容和逐波结果。请保留报告旁的 replays 文件夹。":"本局未内嵌。以下命令按当前工作区的默认参数重跑此种子，历史版本和试算需选用原设置。"}</p>${file?"":'<code>python tests/balance.py --seed '+esc(seed)+' --replay</code>'}</section>`;
    }
  }
  return html + table("对局列表",matches,{hint:"点击种子查看单局复盘。"});
}


// Unit support and resource costs use different dimensions, so switch
// metrics explicitly instead of synthesising one strength score.
const barConfig = {
  守军:["守军","名称","每百金伤害","路线出场率","存活率","承伤","治疗","吸收","控制秒","光环秒","支援击杀"],
  发兵:["发兵","名称","突破率","每百木伤害","路线出场率","王座伤害","超时罚伤","控制秒"],
  元素:["元素反应","反应","每局触发","额外伤害","每次伤害","控制秒"],
  增益:["增益","增益","出现后选择率","出现率","选择"],
  策略:["策略","打法","折算得分率","胜率","平局率","本方漏怪","对方漏怪","预计分钟"],
};
function bars() {
  if(!barConfig[page]) return "";
  const [name,key,...choices]=barConfig[page];
  const read=d=>vals(d?.tables?.[name]).filter(r=>!r.等级 || r.等级==="合计");
  const rows=read(current()), others=read(ref());
  const available=choices.filter(k=>rows.some(r=>numeric(r[k])));
  if(!available.length) return "";
  if(!available.includes(chartKey)) chartKey=available[0];
  const field=chartKey;
  const item=r=>[r[key],r.模式].filter(Boolean).join(" · ");
  const refValues=new Map(others.map(r=>[item(r),r[field]]));
  const max=Math.max(1,...[...rows,...others].map(r=>r[field]).filter(numeric));
  const content=rows.map(r=>{
    const v=r[field], c=refValues.get(item(r));
    const detail=item(r)+" · "+field+" "+fmt(v)+(numeric(c)?"　对照 "+fmt(c):"");
    return `<div class="bar" title="${esc(detail)}">
      <span>${esc(item(r))}</span>
      <div class="track"><i style="width:${numeric(v)?v/max*100:0}%"></i>${numeric(c)?'<em style="left:'+c/max*100+'%"></em>':""}</div>
      <b>${show(field,v)}</b></div>`;
  }).join("");
  const withRef=others.some(r=>numeric(r[field]));
  return `<section class="box"><div class="row"><h2>${esc(name)}表现</h2><select aria-label="表现指标" id="bar-key">${available.map(k=>option(k,k,k===field)).join("")}</select></div>
    <div class="legend"><span><i class="line"></i>${esc(label(current()))}</span>${withRef?'<span><b style="color:#b57026">┃</b>'+esc(label(ref()))+'</span>':""}</div>
    <div class="bars">${content}</div></section>`;
}
function experiments() {
  const variants=datasets.filter(d=>d.tables?.参数试算?.length);
  if (!variants.length) return "";
  const inputs=variants.flatMap(d=>d.tables.参数试算.map(r=>({"方案":d.name,...r})));
  const affected=new Set(inputs.map(r=>/^wave\.(\d+)\./.exec(r.参数)?.[1]).filter(Boolean).map(Number));
  const summary=datasets.map(d=>({"方案":d.name,"局数":d.n,...d.summary}));
  const rows=datasets.flatMap(d=>vals(d.waves).filter(r=>affected.has(r.波次)).map(r=>({"方案":d.name,...r})));
  return table("全局对比",summary,{hint:"点击方案名切换到对应总览。预计和战斗时长均以分钟为单位。"})+
    (rows.length ? table("指定波次",rows,{hint:"点击波次查看对应方案下的波次明细。"}) : "")+
    table("参数明细",inputs);
}
const descriptions = {
  波次难度:"漏线率统计发生漏怪的路线占比，漏怪率统计漏出的个体占比。分母只包含实际到达该波的对局。",
  王座:"失血在波末回血前统计，便于发现被回复能力掩盖的压力。",
  守军:"守军每上场一波记一次出场。伤害、承伤和辅助数据按每次出场平均，单位成本含升级。对照中的正收益表示该兵种帮助己方减少漏怪。",
  发兵:"发兵贡献按派出方统计，漏怪按接收路线统计。专项对照以相同战场移除一只增援后的结果为准。",
  元素:"反应伤害已包含在有效伤害中。控制效果单独统计，不能直接折算为伤害。",
  增益:"AI 漏怪后更倾向选择防守牌。增益对照将本牌与同一战局中另两张候选牌的平均效果比较。净漏怪收益包括己方减少和对方增加的漏怪数。",
  策略:"每组使用相同种子换边两次。平局各计半分。页首局数为普通 AI 对照样本，策略对战另计，每种打法的实际局数为换边组数的两倍。",
  置信区间:"同一局的八条路线共享波次和王座，以种子为统计单位。样本很少时，区间仅作参考。时长以分钟为单位，逐波战斗时间用秒。",
  版本差异:"下表使用生成报告时的固定对照组。顶部对照选项只影响总览指标和图表。",
  参数试算:"试算仅在模拟环境中生效。表中列出本批次全部方案，原值取自当前工作区。",
};
function render() {
  const d=current(), tables=d.tables||{};
  tip.hidden=true; tableJobs=[]; graphJob=null;
  const groups={王座:"战局分析",守军:"战斗单位",策略:"专项与复盘"};
  nav.innerHTML=pages.map((p,i)=>(groups[p]?`<span>${groups[p]}</span>`:"")+
    `<button data-nav="${i}"${p===page?' aria-current="page"':""}>${icon(p)}${esc(p)}</button>`).join("");
  const active=nav.querySelector("[aria-current]");
  if (innerWidth<=1020) nav.scrollLeft=active.offsetLeft-nav.clientWidth/2;
  const title = `<div class="heading"><div><h1>${esc(page==="总览"?"平衡总览":page)}</h1><p>${esc(label(d))}　·　${esc(data.suite)}　·　${esc(fmt(d.n))} 局</p></div>
    <div class="tags">${d.hash?'<small title="'+esc(d.hash)+'">'+esc(String(d.hash).slice(0,10))+'</small>':""}${data.baseline?'<span class="mark">基准 '+esc(data.baseline)+'</span>':""}</div></div>`;
  let body="";
  if(page==="总览") body=overview();
  else if(page==="单局复盘") body=replay();
  else {
    if (page==="波次难度") body=waveChart()+table("波次明细",d.waves,{filterWave:true});
    if (page==="王座") body=graph("王座承压","waves",["王座失血","受击率"],{},true);
    if (page==="经济") body=graph("逐波经济","economy",columns(vals(d.economy)).filter(k=>k!=="波次" && k!=="样本"))+
      table("经济明细",d.economy,{filterWave:true});
    const section=names.filter(k=>tablePage(k)===page && k!=="参数试算" && vals(tables[k]).length);
    if (page==="参数试算") body+=experiments();
    if (page==="版本差异") section.sort((a,b)=>Number(b==="版本差异")-Number(a==="版本差异"));
    if (page==="发兵" && vals(tables["兵种对照"]).some(r=>r.类型==="增援")) section.unshift("兵种对照");
    body+=bars();
    if(page==="王座" && (!section.length || (wave!=null && !section.some(k=>tables[k].some(r=>r.波次!=null))))) {
      body+=table("王座逐波数据",d.waves,{filterWave:true});
    }
    for(const k of section) {
      const rows=k==="兵种对照" ? tables[k].filter(r=>r.类型===(page==="发兵"?"增援":"守军")) : tables[k];
      body+=table(k,rows,{filterWave:page==="王座" && rows.some(r=>r.波次!=null)});
    }
    if (!body) {
      const prompt={策略:"请选择策略专项并重新生成报告。",参数试算:"请先运行参数试算，再切换到对应方案。",版本差异:"选择包含版本差异的工作区或试算方案。"};
      body=`<section class="box"><h2>该数据集未记录此项</h2>${empty(prompt[page]||"旧版本可能缺少对应统计接口，或本轮未运行该专项。")}</section>`;
    }
    if (descriptions[page]) body='<div class="context">'+esc(descriptions[page])+'</div>'+body;
  }
  main.innerHTML=title+body;
  tableJobs.forEach(f=>f());
  if(graphJob) graphJob();
  if($("show-alerts")) $("show-alerts").onclick=()=>$("table-0").scrollIntoView();
  if($("bar-key")) $("bar-key").onchange=e=>{chartKey=e.target.value; render();};
  if($("seed")) $("seed").onchange=e=>go("单局复盘",null,+e.target.value);
}
nav.onclick=e=>{const btn=e.target.closest("[data-nav]"); if(btn) go(pages[+btn.dataset.nav]);};
main.onclick=e=>{
  const btn=e.target.closest("button"); if(!btn) return;
  const a=btn.dataset;
  if("set" in a && datasets[+a.set]) {change(+a.set);go("总览");}
  if(a.group && datasets.some(d=>d.name===a.group)) change(datasets.findIndex(d=>d.name===a.group));
  if("seed" in a) go("单局复盘",a.related ? +a.related : null,+a.seed);
  if("clear" in a) go(page,null,seed);
  if("wave" in a) go(["单局复盘","经济","王座"].includes(page)?page:"波次难度",+a.wave,seed);
};
change(0);
render();
})();
