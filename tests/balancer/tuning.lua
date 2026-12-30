-- Test VM only. Build the editor and its validators from the rules it will run.
-- No command, expression or module path is ever taken from the scenario file.
local D = require("tlt_defs")
local R = require("tlt_rules")
local buffs = require("tlt_buffs")
local reactions = require("tlt_elements").tuning
local T = require("tlt_locale")
local M = {fields={}}
local overrides, setters = {}, {}

local function add(group, item, title, key, before, minimum, maximum, step, set)
    assert(not setters[key] and before ~= nil, key)
    M.fields[#M.fields+1] = {
        group=group, item=item, title=title, key=key, before=before,
        minimum=minimum, maximum=maximum, step=step or 1,
    }
    setters[key] = set
end

-- Use the final formation. The raw wave attributes also scale reinforcements.
local function waveField(i, wave, formation, role, label, field, title, lo, hi, step)
    local item = string.format("第 %d 波 · %s", i, wave.name)
    local key = "wave."..i.."."..role.."."..field
    local normal = role == "normal"
    local before = formation[normal and "melee" or role][field]
    if normal and before ~= formation.ranged[field] then
        before = before.." / "..formation.ranged[field]
    end
    add("波怪和首领", item, label.." · "..title, key, before, lo, hi, step, function(value)
        local roles = overrides[wave] or {melee={},ranged={},boss={}}
        overrides[wave] = roles
        if normal then
            roles.melee[field], roles.ranged[field] = value, value
        else
            roles[role][field] = value
        end
    end)
end

for i, wave in ipairs(D.waves) do
    local formation = D.Formation(wave)
    for _, pair in ipairs({{"normal","全部普通怪（近 / 远）"}, {"melee","近战"},
                            {"ranged","远程"}, {"boss","首领"}}) do
        if pair[1] == "normal" or formation[pair[1]] then
            waveField(i, wave, formation, pair[1], pair[2], "hp", "生命", 1, 100000)
            waveField(i, wave, formation, pair[1], pair[2], "damage", "攻击", 1, 10000)
            waveField(i, wave, formation, pair[1], pair[2], "range", "射程", .5, 30, 0)
        end
    end
end

local function attr(group, item, obj, key, field, title, lo, hi, step)
    add(group, item, title, key.."."..field, obj[field], lo, hi, step,
        function(value) obj[field] = value end)
end
for i, u in ipairs(D.units) do
    local key = "guard."..i
    attr("守军", u.name, u, key, "cost", "招募价（金），升级与出售同步", 1, 10000)
    attr("守军", u.name, u, key, "hp", "一级生命", 1, 100000)
    attr("守军", u.name, u, key, "damage", "一级攻击", 1, 10000)
    attr("守军", u.name, u, key, "range", "射程", .5, 30, 0)
    -- At normal attack speed the combat engine rounds the interval to 100 ms.
    add("守军", u.name, "有效攻击间隔（秒，精确至 0.1 秒）", key..".interval",
        math.floor(u.interval*10+.5)/10, .1, 30, .1, function(value) u.interval = value end)
end
for i, u in ipairs(D.sends) do
    local key = "send."..i
    attr("发兵", u.name, u, key, "cost", "木材价格，默认同步收入", 10, 10000, 10)
    attr("发兵", u.name, u, key, "income", "单次发兵增加的每波金币", 0, 1000)
    attr("发兵", u.name, u, key, "health", "相对波次基础生命的倍率", .01, 100, 0)
    attr("发兵", u.name, u, key, "damage", "相对波次基础攻击的倍率", .1, 100, 0)
    attr("发兵", u.name, u, key, "speed", "基础移动速度", .1, 30, 0)
end
for i, b in ipairs(buffs.defs) do
    local key = "buff."..i
    local name = (b.offense and "进攻 · " or "防守 · ")..T.Buff(i)
    attr("增益", name, b, key, "value", "效果强度（%）", 0, i == buffs.BULWARK and 100 or 1000)
    if b.control then attr("增益", name, b, key, "control", "控制时长加成（%）", 0, 1000) end
    if b.period then attr("增益", name, b, key, "period", "间隔（秒）", 1, 120) end
    if b.threshold then attr("增益", name, b, key, "threshold", "触发血线（%）", 1, 100) end
end

local start = R.New(4, 1).teams[1].lanes[1]
local economy = {
    gold=start.gold, wood=start.wood, income=start.income,
    workerCost=D.WorkerCost(1), techCost=D.TechCost(0), techStep=D.TechCost(1)-D.TechCost(0),
    woodBase=D.Wood(1, 0), woodStep=D.Wood(1, 1)-D.Wood(1, 0),
}
local hp0 = D.KingStats(1, 1, {0,0,0})
local hp1, _, heal = D.KingStats(1, 1, {1,0,1})
local king = {
    cost=D.KingCost(1,0), step=D.KingCost(1,1)-D.KingCost(1,0),
    hp=hp0, hpStep=hp1-hp0, attack=100, heal=heal,
}
for _, row in ipairs({
    {"gold", "初始金币"}, {"wood", "初始木材"}, {"income", "初始每波金币收入"},
    {"workerCost", "伐木工价格（金）", 1}, {"techCost", "首级工具价格（金）", 1},
    {"techStep", "每级工具涨价（金）"}, {"woodBase", "每人每波产木"},
    {"woodStep", "每级工具增加每人产木"},
}) do
    attr("经济", "金木收支", economy, "economy", row[1], row[2], row[3] or 0, 10000)
end
for _, row in ipairs({
    {"cost", "首次强化价格（木）", 1}, {"step", "每级强化涨价（木）"},
    {"hp", "每路基础生命", 1}, {"hpStep", "每级每路增加生命"},
    {"attack", "攻击力占原值（%）", 1, 1000}, {"heal", "每级每路波后回血"},
}) do
    attr("王座", "全队王座", king, "king", row[1], row[2], row[3] or 0, row[4] or 100000)
end

if reactions then
    for _, row in ipairs({
        {"vaporizeStrong","蒸发","火后水总倍率",1,10,0}, {"vaporizeWeak","蒸发","水后火总倍率",1,10,0},
        {"meltStrong","融化","冰后火总倍率",1,10,0}, {"meltWeak","融化","火后冰总倍率",1,10,0},
        {"freeze","冻结","普通冻结时长（0.1 秒）",1,100}, {"chill","冻结","首领减速时长（0.1 秒）",1,100},
        {"overload","超载","附加伤害占攻击力（%）",1,1000},
        {"charge","感电","每次伤害占攻击力（%）",1,1000},
        {"superconduct","超导","附加伤害占攻击力（%）",1,1000},
        {"conduct","超导","易伤时长（0.1 秒）",1,100},
    }) do
        attr("元素反应", row[2], reactions, "reaction", row[1], row[3], row[4], row[5], row[6])
    end
end

-- Called once, after Python has validated the whole scenario, before R.New.
function M.apply(changes)
    assert(not M.applied, "同一模拟环境只能载入一个试算方案")
    M.applied = true
    for key, value in pairs(changes) do setters[key](value) end
    if next(overrides) then
        local original = D.Formation
        D.Formation = function(wave)
            local result = original(wave)
            for role, fields in pairs(overrides[wave] or {}) do
                for field, value in pairs(fields) do result[role][field] = value end
            end
            return result
        end
    end
    if changes["economy.gold"] or changes["economy.wood"] or changes["economy.income"] then
        local original = R.New
        R.New = function(n, seed)
            local s = original(n, seed)
            for _, team in ipairs(s.teams) do
                for _, lane in ipairs(team.lanes) do
                    lane.gold, lane.wood, lane.income = economy.gold, economy.wood, economy.income
                end
            end
            return s
        end
    end
    if changes["economy.workerCost"] then
        function D.WorkerCost(n) if n < D.MaxWorkers then return economy.workerCost end end
    end
    if changes["economy.techCost"] or changes["economy.techStep"] then
        function D.TechCost(n) if n < D.MaxTech then return economy.techCost + economy.techStep*n end end
    end
    if changes["economy.woodBase"] or changes["economy.woodStep"] then
        function D.Wood(n, tech) return n*(economy.woodBase + economy.woodStep*tech) end
    end
    if changes["king.cost"] or changes["king.step"] then
        function D.KingCost(_, n) if n < D.MaxKingLevel then return king.cost + king.step*n end end
    end
    if changes["king.hp"] or changes["king.hpStep"] or changes["king.attack"] or changes["king.heal"] then
        local original = D.KingStats
        D.KingStats = function(n, wave, levels)
            local hp, damage, recovery = original(n, wave, levels)
            if changes["king.hp"] or changes["king.hpStep"] then hp = n*(king.hp+king.hpStep*levels[1]) end
            if changes["king.attack"] then damage = math.max(1, math.floor(damage*king.attack/100+.5)) end
            if changes["king.heal"] then recovery = n*king.heal*levels[3] end
            return hp, damage, recovery
        end
    end
end
return M
