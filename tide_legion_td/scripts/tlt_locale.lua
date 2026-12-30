-- Configure once at mod startup, before the catalogue and widgets load.
-- Combat keys, user names, save data and commands never depend on language.
local T = {en=true}
function T.Configure(server, personal)
    if personal=="en" or personal=="zh" then server = personal end
    T.en = server~="zh"
end

local words = {
    ["潮汐军团"]="Tide Legion", ["潮汐之门"]="Tide Gate",
    ["登上潮汐岛"]="Enter Tide Island",
    ["右键登岛，和同伴一起守卫王座。"]="Right-click to enter the island and defend the throne.",
    ["兵营"]="Barracks", ["招募兵营"]="Barracks", ["伐木场"]="Lumber Camp",
    ["发兵营地"]="Outpost", ["发兵营"]="Outpost", ["王座祭坛"]="Throne Altar",
    ["%d 路"]="Lane %d", ["准备期开放"]="Opens during prep",
    ["先取消准备"]="Unready first", ["靠近后右键"]="Move closer and right-click",
    ["右键打开"]="Right-click to open", ["请使用自己的建筑"]="Use your own buildings",
    ["%s  ·  %s  ·  %d 级  ·  左键管理"]="%s  ·  %s  ·  Lv %d  ·  Click to manage",
    ["电脑 %d"]="AI %d", ["敌军电脑 %d"]="Rival AI %d",
    ["普通"]="Normal", ["穿刺"]="Pierce", ["魔法"]="Magic",
    ["轻甲"]="Light", ["重甲"]="Heavy", ["奥术"]="Arcane",
    ["水"]="Water", ["火"]="Fire", ["冰"]="Ice", ["雷"]="Storm",
    ["蒸发"]="Vaporize", ["融化"]="Melt", ["冻结"]="Freeze",
    ["超载"]="Overload", ["感电"]="Shock", ["超导"]="Superconduct",
    ["遇火蒸发 ×2    遇冰冻结    遇雷感电"]="Fire ×2 · Ice freezes · Storm shocks",
    ["遇水蒸发 ×1.5    遇冰融化 ×2    遇雷超载"]="Water ×1.5 · Ice ×2 · Storm overloads",
    ["遇水冻结    遇火融化 ×1.5    遇雷超导"]="Water freezes · Fire ×1.5 · Storm conducts",
    ["遇水感电    遇火超载    遇冰超导"]="Water shocks · Fire overloads · Ice conducts",

    ["岩甲守卫"]="Stoneguard", ["受到的伤害降低25%"]="Takes 25% less damage",
    ["野牛重卫"]="Ox Guard", ["每三击震伤周围敌人"]="Every third strike hits nearby enemies",
    ["猪人盾卫"]="Shield Pig", ["每三击格挡一次，保护附近友军"]="Blocks every third hit and protects allies",
    ["狼牙猎手"]="Fang Hunter", ["每三击追加一次连击"]="Every third strike deals double damage",
    ["螳螂刀客"]="Mantis", ["无视抗性，每四击双倍暴击"]="Ignores resistance. Double damage every 4 hits",
    ["暗影狂徒"]="Berserker", ["吸血20%，半血以下攻速提升50%"]="20% lifesteal. Attacks 50% faster below half HP",
    ["羽箭斥候"]="Bow Scout", ["远距离单体射击"]="Long-range, single-target attacks",
    ["寒霜术士"]="Frost Mage", ["命中后减速并降低攻速"]="Slows movement and attacks on hit",
    ["熔火术士"]="Magma Mage", ["攻击溅射周围敌人"]="Hits nearby enemies with splash damage",
    ["蛛丝祭司"]="Silk Priest", ["定期治疗受伤最重的友军"]="Periodically heals the most wounded ally",
    ["战鼓统领"]="Drummer", ["周围友军攻速提高20%"]="Nearby allies attack 20% faster",
    ["月光贤者"]="Moon Sage", ["施加护盾，削弱敌军攻击"]="Shields an ally and weakens enemy attacks",
    ["潮涌斥兵"]="Tide Scout", ["低价增援，数量压制"]="Low-cost reinforcement for mass attacks",
    ["甲壳卫士"]="Shell Guard", ["重甲高血，掩护后排"]="Heavy armor and high HP protect the back line",
    ["疾风旗手"]="Wind Herald", ["附近敌军移速和攻速提高20%"]="Nearby raiders move and attack 20% faster",
    ["珊瑚祭司"]="Reef Priest", ["周期治疗同行部队"]="Periodically heals a fellow raider",
    ["裂甲猎手"]="Sunderer", ["破甲使目标多受25%伤害"]="Sundered targets take 25% more damage",
    ["深渊领主"]="Abyss Lord", ["高血量重装增援，攻击带溅射"]="Heavily armored with high HP and splash attacks",

    ["浅滩来客"]="Shoal Raiders", ["礁石爬兵"]="Reef Crawlers", ["雾海猎群"]="Mist Hunters",
    ["暗流巫徒"]="Tide Acolytes", ["首领·铁螯"]="Boss · Ironclaw", ["赤潮前锋"]="Red Tide",
    ["碎贝射手"]="Shell Archers", ["海沟甲卫"]="Trench Guard", ["弦月咒群"]="Moon Casters",
    ["首领·吞浪"]="Boss · Maw", ["暴雨奔袭"]="Squall", ["珊瑚重装"]="Coral Knights",
    ["失落星巫"]="Star Mages", ["逐风游骑"]="Wind Riders", ["首领·岩鳞"]="Boss · Stonescale",
    ["潮汐守望"]="Tide Watch", ["裂帆突击"]="Sail Rippers", ["沉船军阵"]="Wreck Legion",
    ["夜幕降临"]="Nightfall", ["首领·潮汐之心"]="Boss · Tideheart",
    ["潮涌鱼人"]="Merm", ["鱼人卫兵"]="Guard", ["甲壳爬兵"]="Slurtle", ["兔人前锋"]="Bunnyman",
    ["发条骑士"]="Knight", ["蜘蛛"]="Spider", ["高脚鸟"]="Tallbird", ["赤牙猎犬"]="Fire Hound",
    ["苍牙猎犬"]="Ice Hound", ["月亮鱼人"]="Moon Merm", ["海象吹箭手"]="Walrus",
    ["发条主教"]="Bishop", ["暗影主教"]="Shade",
}

-- Stable, language-neutral codes are sent over RPC, including failures before
-- a player has entered the island. Both clients use their own dictionaries.
local messages = {
    no_island={"未生成潮汐岛，请新建带海洋的默认地表世界。","No island found. Create a default surface world with ocean."},
    no_gate={"绚丽之门附近找不到可放置潮汐之门的空地。","No clear space for the Tide Gate near the Florid Postern."},
    use_gate={"请从潮汐之门登岛。","Enter through the Tide Gate."},
    invalid_view={"观战位置无效","Invalid viewing position"},
    closed={"潮汐岛尚未开放","Tide Island is not open yet"},
    dead={"请先复活再登岛","Revive before entering the island"},
    distant={"请靠近潮汐之门","Move closer to the Tide Gate"},
    dismount={"请先下船、下坐骑、放下重物并恢复人形","Leave your boat, dismount, drop heavy items and return to human form."},
    cursor={"请先收好手中的物品","Put away the item on your cursor first."},
    full={"参战席已满","All command slots are taken"},
    claim={"仅观众可在准备期接手空缺的电脑席位","Spectators can claim an AI lane during prep."},
    travel={"暂时无法前往兵营","Cannot reach the barracks right now"},
    view={"观战位置暂不可用","Viewing position unavailable"},
    own={"请使用自己兵线的建筑","Use the buildings in your own lane"},
    cancel={"请先取消准备","Unready before making changes"},
    approach={"请再靠近建筑，右键打开","Move closer and right-click the building"},
    open={"请先右键打开对应建筑","Right-click the matching building first"},
    far={"已走远，请重新靠近建筑","Move back to the building"},
    back={"请回到自己的布阵区","Return to your deployment grid"},
    phase={"当前阶段不能这样操作","Action unavailable in this phase"},
    stale={"指令已过期，已同步战况","Order expired. Battle status updated."},
    failed={"无法执行指令","Unable to carry out this order"},
    prep={"仅准备期可操作","Only available during prep"},
    lane={"无效路线","Invalid lane"},
    unready={"请先取消就绪","Unready first"},
    empty={"请选择空格","Choose an empty cell"},
    hand={"兵种不在手牌中","This unit is not in your hand"},
    gold={"金币不足","Not enough gold"},
    guard={"请先选择守军","Select a defender first"},
    move={"请选择另一格","Choose a different cell"},
    max_level={"守军已满级","Defender is at maximum level"},
    limit={"已达上限","Limit reached"},
    upgrade={"无效强化","Invalid upgrade"},
    throne={"国王已满级","Throne upgrade maxed out"},
    wood={"木材不足","Not enough wood"},
    target={"无效增援或路线","Invalid reinforcement or lane"},
    cap={"目标路线本波增援已满","Target lane is full for this wave"},
    changed={"手牌已更新，请确认后重抽","Your hand changed. Check it before rerolling."},
    exhausted={"本局重抽次数已用尽","No rerolls left"},
    invalid={"无效操作","Invalid action"},
    buff={"本波增益选择无效","Invalid buff for this wave"},
}
local codes = {}
for key, row in pairs(messages) do
    codes[row[1]], words[row[1]] = key, row[2]
end
function T.Code(reason)
    return reason and (codes[reason] or "failed") or nil
end
function T.Message(code)
    return (messages[code] or messages.failed)[T.en and 2 or 1]
end

local widgets
local function translate(_, original, ...)
    local text = original
    if T.en then
        if not words[original] then widgets = widgets or require("tlt_ui_text") end
        text = words[original] or widgets[original] or original
    end
    if select("#",...)>0 then return string.format(text,...) end
    return text
end
setmetatable(T, {__call=translate})

local buffs = {
    {"狂暴","Fury","造成的伤害提高 %d%%","Damage dealt +%d%%"},
    {"疾袭","Rapid Assault","攻击速度提高 %d%%","Attack speed +%d%%"},
    {"巨兽","Colossus","最大生命和初始生命提高 %d%%","Starting and maximum HP +%d%%"},
    {"冲锋","Onslaught","移动速度提高 %d%%","Movement speed +%d%%"},
    {"收割","Execution","对生命低于 %d%% 的目标增伤 %d%%","Against targets below %d%% HP, damage +%d%%"},
    {"元素狂潮","Elemental Surge","反应额外伤害 +%d%%，冻结与减速时长 +%d%%","Reaction bonus +%d%%, freeze and chill time +%d%%"},
    {"英勇","Valor","造成的伤害提高 %d%%","Damage dealt +%d%%"},
    {"迅捷","Swiftness","攻击速度提高 %d%%","Attack speed +%d%%"},
    {"坚壁","Bulwark","受到的伤害降低 %d%%","Damage taken −%d%%"},
    {"守护屏障","Aegis","开战获得最大生命 %d%% 的护盾","Start with a shield worth %d%% of max HP"},
    {"潮汐复苏","Tidal Renewal","每 %d 秒恢复最大生命的 %d%%","Heal %d%% of max HP every %d seconds"},
    {"元素共鸣","Resonance","反应额外伤害 +%d%%，冻结与减速时长 +%d%%","Reaction bonus +%d%%, freeze and chill time +%d%%"},
}
function T.Buff(id)
    local row = buffs[id]
    if not row then return "", "" end
    local spec = require("tlt_buffs").defs[id]
    local a, b = spec.value, spec.control
    if spec.threshold then a, b = spec.threshold, spec.value end
    if spec.period then
        if T.en then b = spec.period else a, b = spec.period, spec.value end
    end
    local language = T.en and 2 or 1
    return row[language], string.format(row[language+2],a,b)
end

-- Resolve only synthetic names. A human keeps their nickname while offline.
function T.View(view)
    if view.notice then view.notice = T.Message(view.notice) end
    for i, p in ipairs(view.people or {}) do
        if p.ai then p.name = T("电脑 %d", i) end
    end
    for side, team in ipairs(view.standings or {}) do
        for i, p in ipairs(team.lanes) do
            if p.ai then p.name = T(side==1 and "电脑 %d" or "敌军电脑 %d", i) end
        end
    end
end
return T
