-- The preview shows the deployment, not the live kill counter. Its rows use
-- the same formation and native portraits as the server's fixed spawns.
local T = require("tlt_locale")
local S = require("widgets/tlt_skin")
local D = require("tlt_defs")
local Art = require("tlt_art")
local fmt = string.format
local weak = {["轻甲"]="穿刺", ["重甲"]="魔法", ["奥术"]="普通"}

local function troop(parent, y, label, colour, boss)
    local row = S.node(parent, 0, y)
    S.box(row, 0, 0, 428, 48, S.dim)
    S.box(row, -213, 0, 3, 45, colour)
    row.frame = S.frame(row, -184, 0, 44, 44)
    row.model = S.portrait(row, -184, 0, 37, 37)
    S.text(row, -139, 0, 17, colour, label, 40)
    row.nameLabel = S.text(row, boss and -70 or -80, 0, 17, S.pale, "", boss and 56 or 75)
    row.count = S.text(row, -18, 0, 19, S.gold, "", 42)
    row.hp = S.text(row, 45, 0, 19, S.pale, "", 62)
    row.damage = S.text(row, 111, 0, 19, S.pale, "", 56)
    row.range = S.text(row, 178, 0, 19, S.pale, "", 55)
    return row
end

local function breakdown(parent, x)
    local icon = S.elementIcon(parent, x, 0, 22)
    icon.count = S.text(parent, x+38, 0, 18, S.pale, "", 53)
    function icon:Count(id, count)
        self:Element(id)
        self.count:Write(id and fmt("%s×%d", D.elements[id].name, count) or "")
    end
    return icon
end

local function update(self, d, toast)
    local w, nextWave = D.waves[d.wave], D.waves[d.wave+1]
    local pair, nextPair = d.waveElements, d.nextElements
    local groups = D.Formation(w)
    self:SetPosition(44, toast and 224 or 272)
    S.show(self.normalFrame, not w.boss)
    S.show(self.bossFrame, w.boss)
    self.title:Write(w.name)
    self.matchup:Write(T("%s / %s    建议用%s", T(w.attack), T(w.armor), T(weak[w.armor])))
    for role, row in pairs(self.rows) do
        local stats = groups[role]
        S.show(row, stats)
        if stats then
            local boss = role=="boss"
            local element = boss and pair and pair.boss or nil
            row.model:Model("creep", d.wave, boss, nil, element, role)
            row.nameLabel:Write(element and T("%s系", D.elements[element].name) or Art.CreepName(d.wave, role))
            row.count:Write("×"..stats.count)
            row.hp:Write(stats.hp)
            row.damage:Write(stats.damage)
            row.range:Write(fmt("%g", stats.range))
        end
    end
    self.bossIcon:Element(pair and pair.boss)
    self.summary:SetPosition(0, w.boss and -232 or -180)
    self.total:Write(T("每路 %d 名", w.count))
    self.first:Count(pair and pair.a, pair and pair.na)
    self.second:Count(pair and pair.b, pair and pair.nb)
    local incoming = d.lane and #(d.lane.incoming or {}) or 0
    self.extra:Write(incoming>0 and T("本路增援 +%d", incoming) or "")
    local forecast = T("最后一波，守住王座")
    if nextWave then
        forecast = T("下波  %s × %d  ·  %s", nextWave.name, nextWave.count, T(nextWave.armor))
        if nextPair then
            forecast = forecast.."  ·  "..D.elements[nextPair.a].name.." + "..D.elements[nextPair.b].name
        end
    end
    self.forecast:Write(forecast)
    S.show(self, true)
end

return function(parent)
    local p = S.node(parent, 0, 0)
    p.normalFrame = S.panel(p, 0, -114, 448, 228, true)
    p.bossFrame = S.panel(p, 0, -140, 448, 280, true)
    p.title = S.text(p, -130, -19, 21, S.gold, "", 170)
    p.matchup = S.text(p, 84, -19, 18, S.pale, "", 247)
    S.text(p, -125, -45, 16, S.muted, T("作战单位"))
    S.text(p, -18, -45, 16, S.muted, T("数量"))
    S.text(p, 45, -45, 16, S.muted, T("生命"))
    S.text(p, 111, -45, 16, S.muted, T("攻击"))
    S.text(p, 178, -45, 16, S.muted, T("射程"))
    p.rows = {
        melee=troop(p,-83,T("近战"),S.sea),
        ranged=troop(p,-135,T("远程"),S.gold),
        boss=troop(p,-187,T("首领"),S.coral,true),
    }
    p.bossIcon = S.elementIcon(p.rows.boss, -111, 0, 20)
    p.summary = S.node(p, 0, 0)
    p.total = S.text(p.summary, -164, 0, 18, S.pale, "", 96)
    p.first = breakdown(p.summary, -91)
    p.second = breakdown(p.summary, 4)
    p.extra = S.text(p.summary, 145, 0, 17, S.coral, "", 135)
    p.forecast = S.text(p.summary, 0, -27, 17, S.sea, "", 420)
    p.Refresh = update
    p:Hide()
    return p
end
