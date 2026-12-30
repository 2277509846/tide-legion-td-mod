-- One collector per offline Lua VM. Only per-match totals leave Lua.
-- Wave actors are keys here so a delayed hit can outlive its caster.
local B, D, Buff = require("tlt_battle"), require("tlt_defs"), require("tlt_buffs")
local O, hook = {}, {}
local VAPORIZE, MELT, FREEZE, SUPERCONDUCT = 1, 2, 3, 6
local min, max, floor = math.min, math.max, math.floor
local report, rows, actors, hpLedger

local function invested(u)
    if u.kind == "guard" then
        local cost = D.units[u.id].cost
        for level = 1, u.level - 1 do cost = cost + D.UpgradeCost(u.id, level) end
        return cost
    elseif u.kind == "send" then
        local d = D.sends[u.id]
        return d.cost / d.count
    end
    return 0
end

function hook.beginWave(s)
    actors, hpLedger = {}, 0
    for _, u in ipairs(s.units) do
        local key = table.concat({u.kind, u.id, u.level, u.role or "", u.element or 0}, "/")
        local row = rows[key]
        if not row then
            row = {
                kind=u.kind, id=u.id, element=u.element, level=u.level, role=u.role,
                count=0, alive=0, cost=0, damage=0, taken=0, healing=0, renewal=0,
                shield=0, aegis=0, control=0, kills=0, supportKills=0, mitigation=0,
                blocks=0, aura=0, leaks=0, kingDamage=0, timeoutDamage=0,
            }
            report.units[#report.units+1], rows[key] = row, row
        end
        row.count = row.count + 1
        row.cost = row.cost + invested(u)
        actors[u] = {row=row}
        hpLedger = hpLedger + u.hp
    end
end

function hook.heal(u, amount, renewal)
    local row = actors[u].row
    row.healing = row.healing + amount
    if renewal then row.renewal = row.renewal + amount end
    hpLedger = hpLedger + amount
end

-- The spell replaces a weaker shield with max(old, new). Only the added
-- capacity belongs to this cast. Credit consumed points oldest first.
function hook.shield(u, v, amount)
    local target = actors[v]
    local layers = target.layers or {}
    layers[#layers+1] = {row=actors[u].row, left=amount}
    target.layers = layers
end

local function absorb(target, spell, opening)
    while spell > 0 do
        local layer = target.layers[1]
        local used = min(spell, layer.left)
        layer.row.shield = layer.row.shield + used
        spell, layer.left = spell-used, layer.left-used
        if layer.left == 0 then table.remove(target.layers, 1) end
    end
    if opening > 0 then
        local row = target.row
        row.shield, row.aegis = row.shield + opening, row.aegis + opening
    end
end

function hook.block(v)
    local row = actors[v].row
    row.blocks = row.blocks + 1
end

function hook.leak(u)
    local row = actors[u].row
    row.leaks = row.leaks + 1
end

-- A non-stacking aura counts once per recipient and step.
function hook.aura(u, v, protection)
    local row = actors[u].row
    if protection then actors[v].protection = row end
    row.aura = row.aura + 1
end

function hook.primary(u, v, id)
    local target, row = actors[v], actors[u].row
    if u.kind == "guard" then
        if u.id == 8 then target.frost = row
        elseif u.id == 12 then target.weaken = row end
    end
    if id then
        local reaction = report.reactions[id]
        reaction.count = reaction.count + 1
        if id == FREEZE then target.freeze = row end
    end
end

-- Count only steps experienced alive. Overlapping freeze and frost do not
-- give two control seconds for one second of impaired activity.
function hook.control(v)
    local target, row = actors[v]
    if v.frozen > 0 or v.chill > 0 then
        local reaction = report.reactions[FREEZE]
        reaction.control = reaction.control + 1
        row = target.freeze
    else
        row = target.frost
    end
    row.control = row.control + 1
end

local function rounded(n)
    return max(1, floor(n + .5))
end

-- Undo reductions in reverse order to partition mitigation before shields.
-- These avoided points are kept separate from actual HP damage.
local function undo(row, n, factor)
    if factor <= 0 then return n end
    local before = n / factor
    row.mitigation = row.mitigation + rounded(before) - rounded(n)
    return before
end

function hook.hit(u, v, raw, damage, spell, k, scale, burst, id, baseScale)
    local target = actors[v]
    if raw > damage then absorb(target, spell, raw - damage - spell) end
    local n = u.damage * scale * k
    if v.buff == Buff.BULWARK then n = undo(target.row, n, 1 - Buff.defs[v.buff].value / 100) end
    if v.kind == "guard" and v.id == 1 then n = undo(target.row, n, .75) end
    if v.protected then n = undo(target.protection, n, .85) end
    if u.weak > 0 then undo(actors[u].weaken, n, .75) end
    if damage <= 0 then return end

    -- For a multiplied primary swing, compare against that swing without
    -- the reaction. Shields soak the ordinary portion before bonus damage.
    local reaction, extra, conduct = 0, 0, 0
    if burst then
        reaction, extra = id, damage
    else
        local normal = u.damage * (baseScale or scale) * k
        if id == VAPORIZE or id == MELT then
            reaction, extra = id, min(damage, raw - rounded(normal))
        end
        if v.conduct > 0 and (u.damageType == "普通" or u.damageType == "穿刺") then
            conduct = min(damage - extra, rounded(normal) - rounded(normal / 1.2))
        end
    end

    -- Reuse the per-victim buffer across steps. Each hit has five entries.
    local q = target.hits or {}
    local i = #q
    q[i+1], q[i+2], q[i+3], q[i+4], q[i+5] = u, damage, reaction, extra, conduct
    target.hits = q
end

local function credit(u, v, actual)
    local row = actors[u].row
    row.damage = row.damage + actual
    if v.kind == "king" then row.kingDamage = row.kingDamage + actual end
end

local function kill(u, v)
    local row = actors[u].row
    row.kills = row.kills + 1
    if v.enemy and u.kind == "guard" and u.lane ~= v.lane then
        row.supportKills = row.supportKills + 1
    end
end

-- The simulator resolves all pending hits together. Divide only the HP
-- actually lost across them, preserving the game's first lethal hit.
function hook.settle(v)
    local target = actors[v]
    local lost = min(v.hp, v.pending)
    local factor = lost / v.pending
    local q, sum, killer = target.hits, 0, v.killer
    for i = 1, #q, 5 do
        local u, amount, id, extra, conduct = q[i], q[i+1], q[i+2], q[i+3], q[i+4]
        sum = sum + amount
        if not killer and sum >= v.hp then killer = u end
        credit(u, v, amount * factor)
        if extra > 0 then
            local row = report.reactions[id]
            row.damage = row.damage + extra * factor
        end
        if conduct > 0 then
            local row = report.reactions[SUPERCONDUCT]
            row.damage = row.damage + conduct * factor
        end
        q[i], q[i+1], q[i+2], q[i+3], q[i+4] = nil, nil, nil, nil, nil
    end
    assert(sum == v.pending, "unobserved damage")
    if killer and lost == v.hp then kill(killer, v) end
    target.row.taken = target.row.taken + lost
    hpLedger = hpLedger - lost
end

function hook.timeout(u, king, amount)
    if amount == 0 then return end
    local row, target = actors[u].row, actors[king].row
    credit(u, king, amount)
    if amount == king.hp then kill(u, king) end
    row.timeoutDamage = row.timeoutDamage + amount
    target.taken = target.taken + amount
    hpLedger = hpLedger - amount
end

function hook.endWave(s)
    for _, u in ipairs(s.units) do
        if u.hp > 0 then
            local row = actors[u].row
            row.alive = row.alive + 1
            hpLedger = hpLedger - u.hp
        end
    end
    assert(hpLedger == 0, "wave HP ledger mismatch")
    actors = nil
end

function O.start()
    rows, report = {}, {units={}, reactions={}}
    for id in ipairs(D.reactions) do
        report.reactions[id] = {id=id, count=0, damage=0, control=0}
    end
    B.SetObserver(hook)
end

function O.pause()
    B.SetObserver(nil)
end

function O.resume()
    assert(report, "observer not started")
    B.SetObserver(hook)
end

function O.stop()
    O.pause()
    local result = report
    report, rows, actors = nil, nil, nil
    local given, taken, extra = 0, 0, 0
    for _, row in ipairs(result.units) do
        row.control, row.aura = row.control / 10, row.aura / 10
        given, taken = given + row.damage, taken + row.taken
    end
    for _, row in ipairs(result.reactions) do
        row.control = row.control / 10
        extra = extra + row.damage
    end
    assert(math.abs(given - taken) < .0001 and extra <= given + .0001, "damage ledger mismatch")
    return result
end

return O
