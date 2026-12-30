-- Server-only reactions. Durations are integer 100 ms battle steps.
-- IDs match the shared D.elements and D.reactions catalogues.
local Buff = require("tlt_buffs")
-- The offline runner may override this table in its own Lua VM. Values are
-- total multipliers, integer percentages and 100 ms durations respectively.
local tuning = {
    vaporizeStrong=2, vaporizeWeak=1.5, meltStrong=2, meltWeak=1.5,
    overload=80, charge=35, superconduct=40,
    freeze=12, chill=20, conduct=40,
}
local E = {tuning=tuning}
local WATER, FIRE, ICE, THUNDER = 1, 2, 3, 4
local VAPORIZE, MELT, FREEZE, OVERLOAD, CHARGE, SUPERCONDUCT = 1, 2, 3, 4, 5, 6
local reactions = {
    [WATER]   = { [FIRE]=VAPORIZE, [ICE]=FREEZE, [THUNDER]=CHARGE },
    [FIRE]    = { [WATER]=VAPORIZE, [ICE]=MELT, [THUNDER]=OVERLOAD },
    [ICE]     = { [WATER]=FREEZE, [FIRE]=MELT, [THUNDER]=SUPERCONDUCT },
    [THUNDER] = { [WATER]=CHARGE, [FIRE]=OVERLOAD, [ICE]=SUPERCONDUCT },
}

local function boost(u)
    if u.buff == Buff.SURGE or u.buff == Buff.RESONANCE then
        return Buff.defs[u.buff]
    end
end

-- Let all actors spend the step under the same effects before time advances
-- and this step's new attacks land.
function E.Advance(u)
    if u.aura then
        u.auraTime = u.auraTime - 1
        if u.auraTime == 0 then u.aura = nil end
    end
    if u.frozen > 0 then u.frozen = u.frozen - 1 end
    if u.freezeGuard > 0 then u.freezeGuard = u.freezeGuard - 1 end
    if u.chill > 0 then u.chill = u.chill - 1 end
    if u.conduct > 0 then u.conduct = u.conduct - 1 end
end

-- Only the unblocked primary hit may call this. Return a multiplier for
-- that hit, an optional separate burst and the ID of the actual reaction.
function E.Attach(s, u, v)
    local incoming, previous = u.element, v.aura
    if not incoming or v.kind == "king" then return 1 end
    if not previous or previous == incoming then
        v.aura, v.auraTime = incoming, 40
        return 1
    end
    local id = reactions[previous][incoming]
    v.aura, v.auraTime = nil, 0
    local bonus = boost(u)
    if id == FREEZE then
        local ticks = v.boss and tuning.chill or tuning.freeze
        if bonus then ticks = math.floor(ticks * (100 + bonus.control) / 100 + .5) end
        if v.boss then
            v.chill = math.max(v.chill, ticks)
        elseif v.freezeGuard == 0 then
            v.frozen, v.freezeGuard = ticks, ticks + 20
        else
            return 1
        end
    end
    -- The victim may die this step. Capture its position before compaction.
    s.reactions = s.reactions or {}
    s.reactions[#s.reactions + 1] = {id=id, uid=v.uid, x=v.x, z=v.z}
    if id == VAPORIZE or id == MELT then
        -- The ordinary hit is never part of the elemental damage bonus.
        local strong = id == VAPORIZE and incoming == WATER or id == MELT and incoming == FIRE
        local factor = id == VAPORIZE
            and (strong and tuning.vaporizeStrong or tuning.vaporizeWeak)
            or (strong and tuning.meltStrong or tuning.meltWeak)
        local extra = factor - 1
        if bonus then extra = extra * (100 + bonus.value) / 100 end
        return 1 + extra, nil, id
    end
    if id == FREEZE then return 1, nil, id end
    return 1, id, id
end

local function shock(battle, u, v, deal, scale)
    deal(u, v, scale, true, CHARGE)
    local queue = battle.shocks
    queue[#queue + 1] = {ticks=10, source=u, victim=v, zone=v.zone, scale=scale}
end

-- 'others' is the same team/zone list as the attack, including at the
-- throne where multiple lanes merge. Tie breaks follow stable spawn order.
function E.Burst(s, id, u, target, others, deal)
    local bonus = boost(u)
    local percent = id == OVERLOAD and tuning.overload or id == SUPERCONDUCT and tuning.superconduct or tuning.charge
    local scale = percent * (100 + (bonus and bonus.value or 0)) / 10000
    local first, second, d1, d2 = nil, nil, math.huge, math.huge
    for i = 1, #others do
        local v = others[i]
        if v.kind ~= "king" and v.zone == target.zone then
            local dx, dz = v.x - target.x, v.z - target.z
            local d = dx*dx + dz*dz
            if d <= 9 then
                if id == OVERLOAD then
                    deal(u, v, scale, true, id)
                elseif id == SUPERCONDUCT then
                    deal(u, v, scale, true, id)
                    v.conduct = tuning.conduct
                elseif v ~= target and v.pending < v.hp then
                    if d < d1 then
                        second, d2, first, d1 = first, d1, v, d
                    elseif d < d2 then
                        second, d2 = v, d
                    end
                end
            end
        end
    end
    if id == CHARGE then
        shock(s.battle, u, target, deal, scale)
        if first then shock(s.battle, u, first, deal, scale) end
        if second then shock(s.battle, u, second, deal, scale) end
    end
end

-- The second pulse follows the original victims, without retargeting.
-- Keep the attacker's lane for rewards even when it died after the cast.
function E.Delayed(battle, deal)
    local queue, kept = battle.shocks, 0
    for i = 1, #queue do
        local charge = queue[i]
        local v = charge.victim
        if v.hp > 0 and v.zone == charge.zone then
            charge.ticks = charge.ticks - 1
            if charge.ticks == 0 then
                deal(charge.source, v, charge.scale, true, CHARGE)
            else
                kept = kept + 1
                queue[kept] = charge
            end
        end
    end
    for i = #queue, kept + 1, -1 do queue[i] = nil end
end
return E
