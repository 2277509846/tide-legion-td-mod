-- Shared catalogue. Money, hit points and damage are integers on both peers.
local T = require("tlt_locale")
local D = {
    MaxWorkers = 10, MaxTech = 5, MaxKingLevel = 5, MaxSends = 12,
    MaxRerolls = 5, RerollPrice = 20, BuildTime = 40, FirstBuildTime = 60, FightLimit = 120,
    Pace = 1.55,
}

-- Element IDs are shared by the simulator, card badges and actor netvars.
-- Tips describe this card hitting an already afflicted target.
local WATER, FIRE, ICE, THUNDER = 1, 2, 3, 4
D.elements = {
    {name="水", icon="water", colour={.33,.73,1}, hint="遇火蒸发 ×2    遇冰冻结    遇雷感电"},
    {name="火", icon="fire", colour={1,.43,.21}, hint="遇水蒸发 ×1.5    遇冰融化 ×2    遇雷超载"},
    {name="冰", icon="ice", colour={.65,1,1}, hint="遇水冻结    遇火融化 ×1.5    遇雷超导"},
    {name="雷", icon="thunder", colour={.85,.59,1}, hint="遇水感电    遇火超载    遇冰超导"},
}
D.reactions = {
    {name="蒸发", colour={1,.83,.46}},
    {name="融化", colour={1,.55,.24}},
    {name="冻结", colour=D.elements[ICE].colour},
    {name="超载", colour={1,.32,.39}},
    {name="感电", colour=D.elements[THUNDER].colour},
    {name="超导", colour={.62,.76,1}},
}

local function unit(name, cost, desc, hp, damage, interval, range, armor, attack, element)
    return { name = name, cost = cost, desc = desc, hp = hp, damage = damage,
        interval = interval * D.Pace, range = range, armor = armor, attack = attack, element = element }
end

D.units = {
    unit("岩甲守卫", 50, "受到的伤害降低25%", 185, 10, 1.4, 1.7, "重甲", "普通", ICE),
    unit("野牛重卫", 90, "每三击震伤周围敌人", 325, 19, 1.6, 2, "重甲", "普通", FIRE),
    unit("猪人盾卫", 70, "每三击格挡一次，保护附近友军", 220, 13, 1.3, 1.7, "重甲", "普通", WATER),
    unit("狼牙猎手", 55, "每三击追加一次连击", 110, 9, .7, 1.8, "轻甲", "普通", WATER),
    unit("螳螂刀客", 75, "无视抗性，每四击双倍暴击", 145, 18, 1, 1.9, "轻甲", "穿刺", THUNDER),
    unit("暗影狂徒", 85, "吸血20%，半血以下攻速提升50%", 170, 20, 1.1, 1.8, "奥术", "普通", THUNDER),
    unit("羽箭斥候", 50, "远距离单体射击", 75, 17, 1, 8, "轻甲", "穿刺", ICE),
    unit("寒霜术士", 70, "命中后减速并降低攻速", 95, 21, 1.3, 7, "奥术", "魔法", ICE),
    unit("熔火术士", 95, "攻击溅射周围敌人", 120, 24, 1.6, 6, "奥术", "魔法", FIRE),
    unit("蛛丝祭司", 65, "定期治疗受伤最重的友军", 110, 11, 1.2, 6, "轻甲", "魔法", WATER),
    unit("战鼓统领", 80, "周围友军攻速提高20%", 200, 15, 1.2, 2, "重甲", "普通", FIRE),
    unit("月光贤者", 90, "施加护盾，削弱敌军攻击", 120, 19, 1.2, 7, "奥术", "魔法", THUNDER),
}

-- Reinforcements scale with the wave and enter from the receiving lane's gate.
local function send(name, cost, desc, health, damage, armor, attack, speed, element)
    return { name = name, cost = cost, desc = desc, count = 1, income = cost / 10,
        health = health, damage = damage, armor = armor, attack = attack, speed = speed, element = element }
end
D.sends = {
    send("潮涌斥兵", 20, "低价增援，数量压制", .52, .55, "轻甲", "穿刺", 1.9, WATER),
    send("甲壳卫士", 40, "重甲高血，掩护后排", 1.45, .55, "重甲", "普通", 1.7, ICE),
    send("疾风旗手", 60, "附近敌军移速和攻速提高20%", .92, .85, "轻甲", "穿刺", 2.2, THUNDER),
    send("珊瑚祭司", 80, "周期治疗同行部队", 1.15, .95, "奥术", "魔法", 1.65, WATER),
    send("裂甲猎手", 120, "破甲使目标多受25%伤害", 1.8, 1.5, "轻甲", "穿刺", 1.9, FIRE),
    send("深渊领主", 200, "高血量重装增援，攻击带溅射", 3.6, 2.1, "重甲", "魔法", 1.6, THUNDER),
}

-- Keep regular creep stats separate from the boss so mercenaries do not
-- inherit the boss multiplier. One boss replaces the last regular creep.
local function wave(name, count, hp, damage, armor, attack, speed, range, boss)
    return { name = name, count = count, hp = hp, damage = damage,
        armor = armor, attack = attack, speed = speed, range = range, boss = boss == true }
end
D.waves = {
    wave("浅滩来客", 6, 52, 6, "轻甲", "普通", 1.6, 1.5),
    wave("礁石爬兵", 7, 62, 7, "重甲", "普通", 1.7, 1.5),
    wave("雾海猎群", 8, 72, 8, "轻甲", "穿刺", 2, 1.6),
    wave("暗流巫徒", 8, 80, 9, "奥术", "魔法", 1.6, 4),
    wave("首领·铁螯", 7, 94, 10, "重甲", "普通", 1.7, 1.7, true),
    wave("赤潮前锋", 10, 104, 12, "轻甲", "普通", 2, 1.6),
    wave("碎贝射手", 10, 119, 13, "轻甲", "穿刺", 1.7, 4.8),
    wave("海沟甲卫", 11, 138, 15, "重甲", "普通", 1.6, 1.8),
    wave("弦月咒群", 11, 156, 17, "奥术", "魔法", 1.8, 3.5),
    wave("首领·吞浪", 10, 180, 19, "奥术", "穿刺", 1.9, 1.8, true),
    wave("暴雨奔袭", 12, 204, 21, "轻甲", "穿刺", 2.3, 1.8),
    wave("珊瑚重装", 12, 235, 24, "重甲", "普通", 1.7, 2),
    wave("失落星巫", 13, 262, 26, "奥术", "魔法", 1.8, 4),
    wave("逐风游骑", 14, 298, 29, "轻甲", "普通", 2.3, 1.7),
    wave("首领·岩鳞", 12, 334, 32, "重甲", "穿刺", 1.8, 2, true),
    wave("潮汐守望", 14, 378, 36, "奥术", "穿刺", 1.8, 4.5),
    wave("裂帆突击", 15, 420, 40, "轻甲", "普通", 2.4, 1.8),
    wave("沉船军阵", 15, 476, 44, "重甲", "魔法", 1.9, 2),
    wave("夜幕降临", 16, 540, 48, "奥术", "魔法", 1.9, 4),
    wave("首领·潮汐之心", 14, 610, 56, "重甲", "普通", 1.9, 2, true),
}

-- Mercenaries still scale from the original wave.damage. Keep the boss
-- multiplier independent of adjustments to the regular formation.
function D.WaveDamage(wave, boss)
    local damage = boss and wave.damage * 2.5 * .73 or wave.damage * .77
    return math.max(1, math.floor(damage + .5))
end

-- Shared by the battle and the forecast. A boss replaces one normal spawn
-- before the remaining fighters split into front and back rows.
function D.Formation(wave)
    local total = wave.count - (wave.boss and 1 or 0)
    local ranged = math.floor(total / 3 + .5)
    local damage = D.WaveDamage(wave, false)
    return {
        melee = {count=total-ranged, hp=math.floor(wave.hp*1.15+.5), damage=damage, range=1.7},
        ranged = {count=ranged, hp=math.floor(wave.hp*.70+.5), damage=damage, range=6},
        boss = wave.boss and {count=1, hp=math.floor(wave.hp*4.5+.5),
            damage=D.WaveDamage(wave, true), range=wave.range} or nil,
    }
end

local counters = {
    ["普通"] = { ["轻甲"] = .8, ["奥术"] = 1.25 },
    ["穿刺"] = { ["重甲"] = .8, ["轻甲"] = 1.25 },
    ["魔法"] = { ["奥术"] = .8, ["重甲"] = 1.25 },
}
function D.Multiplier(attack, armor)
    return counters[attack] and counters[attack][armor] or 1
end

local scale = { 1, 2.2, 4.6 }
function D.Stats(id, level)
    local u, k = D.units[id], scale[level]
    return math.floor(u.hp * k + .5), math.floor(u.damage * k + .5)
end

function D.UpgradeCost(id, level)
    if level < 3 then return D.units[id].cost * level end
end

function D.SellPrice(id, level)
    return math.floor(D.units[id].cost * 2 ^ (level - 1) * .8)
end

function D.RerollCost(used)
    if used < D.MaxRerolls then return used == 0 and 0 or D.RerollPrice end
end

function D.WorkerCost(workers)
    if workers < D.MaxWorkers then return 50 end
end

function D.TechCost(tech)
    if tech < D.MaxTech then return 80 + tech * 20 end
end

function D.Wood(workers, tech)
    return workers * (20 + 4 * tech)
end

function D.KingCost(stat, level)
    if level < D.MaxKingLevel then return 60 + 40 * level end
end

function D.KingStats(n, waveNumber, levels)
    local hp = n * (1500 + 300 * levels[1])
    local damage = math.floor((23 + 3.5 * waveNumber) * (1 + .25 * levels[2]) * (1 + .30 * (n - 1)))
    local heal = n * 35 * levels[3]
    return hp, damage, heal
end
-- Attack and armor are stable keys in the damage table. Only translate
-- these when rendering the tooltips.
for _,list in ipairs({D.units,D.sends,D.waves,D.elements,D.reactions}) do
    for _,entry in ipairs(list) do
        entry.name = T(entry.name)
        if entry.desc then entry.desc = T(entry.desc) end
        if entry.hint then entry.hint = T(entry.hint) end
    end
end
return D
