-- Fixed 100 ms steps. Positions and combat are authoritative Lua data, with
-- no dependence on physics, entity sleep, PVP flags, or nearby wild mobs.
local D = require("tlt_defs")
local M = require("tlt_map")
local E = require("tlt_elements")
local Buff = require("tlt_buffs")
local B = {}
local min, max, floor, sqrt = math.min, math.max, math.floor, math.sqrt
local function round(value) return floor(value + .5) end

-- Optional offline instrumentation. No observer, event log, or extra fields
-- are stored on units or checkpoints, including during instrumented replays.
local observer
function B.SetObserver(callbacks)
    observer = callbacks
end

local function add(s, side, lane, kind, id, level, x, z, hp, damage, def, buff)
    local obj = {
        uid = s.wave * 1000 + #s.units + 1, kind = kind, id = id,
        side = side, lane = lane, zone = kind == "king" and 0 or lane,
        enemy = kind == "creep" or kind == "send",
        level = level, x = x, z = z, hp = hp, maxhp = hp, damage = damage,
        range = def.range or 1.7, speed = (def.speed or 2.3) / D.Pace, damageType = def.attack,
        armor = def.armor, interval = (def.interval or 1.4 * D.Pace) * 10,
        attack = 0, cooldown = 0, hits = 0, shield = 0, skill = 0,
        frost = 0, weak = 0, exposed = 0, pending = 0,
        element = def.element, frozen = 0, freezeGuard = 0, chill = 0, conduct = 0,
    }
    -- Only the temporary fighter changes. Keep base attack intact for
    -- healing, skill shields and the king's timeout penalty.
    local bonus = Buff.defs[buff]
    if bonus and bonus.offense == obj.enemy then
        obj.buff = buff
        if buff == Buff.COLOSSUS then
            obj.maxhp = round(hp * (100 + bonus.value) / 100)
            obj.hp = obj.maxhp
        elseif buff == Buff.ONSLAUGHT then
            obj.speed = obj.speed * (100 + bonus.value) / 100
        elseif buff == Buff.AEGIS then
            obj.aegis = round(hp * bonus.value / 100)
        end
    end
    s.units[#s.units + 1] = obj
    return obj
end

-- One or two centred six-wide rows per group. At the maximum of 16
-- fixed units and 12 reinforcements the fifth row stays on its own side.
local function slot(sx, sz, firstRow, count, index)
    local row = floor((index - 1) / 6)
    local width = min(6, count - row * 6)
    local x = sx + ((index - 1) % 6 - (width - 1) / 2) * 2
    local z = sz + (sz > 0 and 1 or -1) * (3 - firstRow - row) * 1.45
    return x, z
end

local function deploy(s, side, index, lane, formation)
    local attackers = s.teams[3 - side].lanes
    for cell = 1, 30 do
        local u = lane.board[cell]
        if u then
            local x, z = M.Cell(side, index, cell)
            local hp, damage = D.Stats(u.id, u.level)
            local guard = add(s, side, index, "guard", u.id, u.level, x, z, hp, damage, D.units[u.id], lane.buff)
            guard.offset = ((cell - 1) % 6 - 2.5) * 1.2
        end
    end
    local wave = D.waves[s.wave]
    local order = s.wavePlan[s.wave].order
    local sx, sz = M.Spawn(side, index)
    local melee, ranged = formation.melee.count, formation.ranged.count
    local front = melee + (wave.boss and 1 or 0)
    local rearRow = math.ceil(front / 6)
    local sendRow = rearRow + math.ceil(ranged / 6)
    -- Reserve a front slot for the boss, keeping it last in the saved
    -- element order and the deterministic attack sequence.
    local bossSlot = wave.boss and math.ceil(min(6, front) / 2)
    for i = 1, wave.count do
        local boss = wave.boss and i == wave.count
        local role = boss and "boss" or i <= melee and "melee" or "ranged"
        local stats = formation[role]
        local x, z
        if role == "ranged" then
            x, z = slot(sx, sz, rearRow, ranged, i - melee)
        else
            local pos = boss and bossSlot or (bossSlot and i >= bossSlot and i+1 or i)
            x, z = slot(sx, sz, 0, front, pos)
        end
        local u = add(s, side, index, "creep", s.wave, boss and 3 or 1,
            x, z, stats.hp, stats.damage, wave, attackers[index].buff)
        u.role, u.range, u.element = role, stats.range, order[i]
        u.boss, u.reward, u.offset = boss, boss and 24 or 5, (x - sx) * .6
    end
    for i, id in ipairs(lane.incoming) do
        local def = D.sends[id]
        -- The sending commander may have changed their pick after sending.
        -- Keep u.lane as the receiving lane for kills, leaks and standings.
        local sender = attackers[lane.sources and lane.sources[i]]
        local x, z = slot(sx, sz, sendRow, #lane.incoming, i)
        local u = add(s, side, index, "send", id, 1, x, z,
            round(wave.hp * def.health), round(wave.damage * def.damage), def, sender and sender.buff)
        u.reward, u.offset = 2 + floor(def.cost / 40), (x - sx) * .6
        if id == 4 then u.range = 5 end
    end
    lane.incoming, lane.sources = {}, {}
end

function B.Start(s)
    s.units, s.battle, s.reactions = {}, {shocks={}, steps=0}, nil
    local formation = D.Formation(D.waves[s.wave])
    for side = 1, 2 do
        local team, zones = s.teams[side], {}
        for i = 0, s.n do zones[i] = { allies = {}, enemies = {} } end
        s.battle[side] = zones
        local x, z = M.King(side)
        local king = team.king
        local _, damage = D.KingStats(s.n, s.wave, king.levels)
        local u = add(s, side, 1, "king", 1, 1, x, z, king.maxhp, damage,
            { range = 10, interval = D.Pace, armor = "重甲", attack = "普通" })
        u.hp = king.hp
        zones.king = u
        for i = 1, s.n do deploy(s, side, i, team.lanes[i], formation) end
    end
    if observer then observer.beginWave(s) end
end

local function distance2(a, b)
    local dx, dz = a.x - b.x, a.z - b.z
    return dx * dx + dz * dz
end

local function move(u, x, z, stop)
    local dx, dz = x - u.x, z - u.z
    local d = sqrt(dx * dx + dz * dz)
    if d <= stop then return end
    local slow = u.frost > 0 and .55 or u.chill > 0 and .6 or 1
    local speed = u.speed * (u.haste and 1.2 or 1) * slow
    local k = min(d - stop, speed * .1) / d
    u.x, u.z = u.x + dx * k, u.z + dz * k
end

local function nearest(u, others)
    local best, d = nil, math.huge
    for i = 1, #others do
        local v = others[i]
        local dd = distance2(u, v)
        if dd < d then best, d = v, dd end
    end
    return best, d
end

local function aura(u, friends)
    local guard = u.kind == "guard"
    local protect = guard and u.id == 3
    local speed = (guard and u.id == 11) or (u.kind == "send" and u.id == 3)
    if not (protect or speed) then return end
    for i = 1, #friends do
        local v = friends[i]
        if v.kind ~= "king" then
            local d = distance2(u, v)
            if protect and d <= 25 and v ~= u then
                if observer and not v.protected then observer.aura(u, v, true) end
                v.protected = true
            end
            if speed and d <= 64 then
                if observer and not v.haste then observer.aura(u, v, false) end
                v.haste = true
            end
        end
    end
end

local function cast(u, friends)
    if u.skill > 0 then u.skill = u.skill - 1 return end
    local shield = u.kind == "guard" and u.id == 12
    local heal = (u.kind == "guard" and u.id == 10) or (u.kind == "send" and u.id == 4)
    if not (shield or heal) then return end
    local best, fraction = nil, shield and 2 or 1
    for i = 1, #friends do
        local v = friends[i]
        if v.kind ~= "king" and v.hp / v.maxhp < fraction and distance2(u, v) <= 100 then
            best, fraction = v, v.hp / v.maxhp
        end
    end
    if best then
        if shield then
            if observer and u.damage * 2 > best.shield then observer.shield(u, best, u.damage * 2 - best.shield) end
            best.shield = max(best.shield, u.damage * 2)
        else
            local hp = best.hp
            best.hp = min(best.maxhp, best.hp + u.damage * 3)
            if observer then observer.heal(u, best.hp - hp) end
        end
        u.skill = round(30 * D.Pace) - 1
    end
end

-- Attacks land together at the end of the step. Counting the first lethal
-- hit once keeps simultaneous kills, rewards and king ties deterministic.
local function deal(u, v, scale, reaction, reactionID, baseScale)
    local k = D.Multiplier(u.damageType, v.armor)
    if not reaction then
        if u.kind == "guard" and u.id == 5 then k = max(k, 1) end
        if v.conduct > 0 and (u.damageType == "普通" or u.damageType == "穿刺") then k = k * 1.2 end
    end
    if u.weak > 0 then k = k * .75 end
    if v.exposed > 0 then k = k * 1.25 end
    if v.protected then k = k * .85 end
    if v.kind == "guard" and v.id == 1 then k = k * .75 end
    -- Evaluate Execution against current health, before any simultaneous
    -- hits are deducted. This keeps targeting order from changing its bonus.
    if u.buff == Buff.FURY or u.buff == Buff.VALOR or
        (u.buff == Buff.EXECUTION and v.hp * 100 < v.maxhp * Buff.defs[u.buff].threshold) then
        k = k * (100 + Buff.defs[u.buff].value) / 100
    end
    if v.buff == Buff.BULWARK then k = k * (100 - Buff.defs[v.buff].value) / 100 end
    local raw = max(1, round(u.damage * scale * k))
    local absorbed = min(raw, v.shield)
    local damage = raw - absorbed
    v.shield = v.shield - absorbed
    -- Spend the renewable skill shield before the one-time opening shield.
    if v.aegis and damage > 0 then
        local opening = min(damage, v.aegis)
        v.aegis, damage = v.aegis - opening, damage - opening
    end
    if observer then observer.hit(u, v, raw, damage, absorbed, k, scale, reaction, reactionID, baseScale) end
    if not reaction and u.kind == "guard" and u.id == 6 then
        local hp = u.hp
        u.hp = min(u.maxhp, u.hp + round(min(damage, max(0, v.hp - v.pending)) * .2))
        if observer then observer.heal(u, u.hp - hp) end
    end
    v.pending = v.pending + damage
    if v.enemy and not v.killer and v.pending >= v.hp then v.killer = u end
end

local function blocked(v)
    v.hits = v.hits + 1
    local block = v.kind == "guard" and v.id == 3 and v.hits % 3 == 0
    if block and observer then observer.block(v) end
    return block
end

local function swing(s, u, target, others)
    u.attack, u.target = u.attack + 1, target.uid
    local scale, splash = 1
    if u.kind == "guard" then
        if u.id == 2 and u.attack % 3 == 0 then splash = .75
        elseif u.id == 4 and u.attack % 3 == 0 then scale = 2
        elseif u.id == 5 and u.attack % 4 == 0 then scale = 2
        elseif u.id == 9 then splash = .45 end
    elseif u.kind == "send" then
        if u.id == 6 then splash = .45 end
    elseif u.kind == "king" then splash = .4 end
    if not blocked(target) then
        if u.kind == "guard" then
            if u.id == 8 then target.frost = round(20 * D.Pace)
            elseif u.id == 12 then target.weak = round(22 * D.Pace) end
        elseif u.kind == "send" and u.id == 5 then
            target.exposed = round(30 * D.Pace)
        end
        local multiplier, burst, reactionID = E.Attach(s, u, target)
        if observer then observer.primary(u, target, reactionID) end
        deal(u, target, scale * multiplier, nil, reactionID, scale)
        if burst then E.Burst(s, burst, u, target, others, deal) end
    end
    if splash then
        for i = 1, #others do
            local v = others[i]
            if v ~= target and distance2(target, v) <= 10 and not blocked(v) then deal(u, v, splash) end
        end
    end
end

local function leak(s, u)
    if u.leaked then return end
    local team = s.teams[u.side]
    team.leaks = team.leaks + 1
    local lane = team.lanes[u.lane]
    lane.leaks = lane.leaks + 1
    u.leaked = true
    if observer then observer.leak(u) end
end

local function act(s, u, zone, king)
    local friends = u.enemy and zone.enemies or zone.allies
    local others = u.enemy and zone.allies or zone.enemies
    -- Accumulate attack progress in hundredths of a step. A temporary
    -- slowdown matters even when it ends before an attack could land.
    local speed = u.chill > 0 and 60 or u.frost > 0 and 70 or 100
    if u.haste then speed = speed * 1.2 end
    if u.kind == "guard" and u.id == 6 and u.hp * 2 < u.maxhp then speed = speed * 1.5 end
    if u.buff == Buff.RAPID_ASSAULT or u.buff == Buff.SWIFTNESS then
        speed = speed * (100 + Buff.defs[u.buff].value) / 100
    end
    u.cooldown = max(0, u.cooldown - round(speed))
    if u.frozen > 0 then return end
    cast(u, friends)
    if u.zone ~= 0 and #others == 0 then
        if u.enemy then leak(s, u) end
        -- Follow the lane up to the bend before joining the central fight.
        local x = M.Spawn(u.side, u.lane) + u.offset
        local z = u.side == 1 and 32 or -32
        move(u, x, z, 0)
        if math.abs(u.z - z) < 1.5 and math.abs(u.x - x) < 1.5 then u.zone = 0 end
        return
    end
    local target, dd = nearest(u, others)
    if target and dd <= u.range * u.range then
        if u.cooldown == 0 then
            u.victim = target
            u.cooldown = max(100, round(u.interval) * 100)
        end
    elseif u.kind ~= "king" then
        if u.zone == 0 and not u.enemy and (not target or dd > 225) then
            move(u, king.x + u.offset, king.z + u.offset * (u.side == 1 and .5 or -.5), 3)
        elseif target and (u.enemy or u.zone == 0 or dd < 225) then
            move(u, target.x, target.z, u.range * .88)
        end
    end
end

local function reward(s, u)
    local team = s.teams[u.side]
    local killer = u.killer
    if not killer then return end
    if killer.kind == "king" then
        local lane = team.lanes[u.lane]
        lane.gold = lane.gold + floor(u.reward / 2)
    else
        local lane = team.lanes[killer.lane]
        lane.gold, lane.kills = lane.gold + u.reward, lane.kills + 1
        if killer.lane ~= u.lane then lane.support = lane.support + 1 end
    end
end

local function clear(list)
    for i = #list, 1, -1 do list[i] = nil end
end

-- Soft separation keeps units readable at the bend and in melee. Unlike
-- physics collisions, it cannot block a whole wave behind the front rank.
local function spread(list)
    for i = 1, #list - 1 do
        local a = list[i]
        if a.kind ~= "king" then
            for j = i + 1, #list do
                local b = list[j]
                local dx, dz = a.x - b.x, a.z - b.z
                local d = dx * dx + dz * dz
                if d < 1.44 then
                    if d < .00001 then dx, dz, d = .01, 0, .0001 end
                    local k = min(.08, (1.2 - sqrt(d)) * .45) / sqrt(d)
                    if a.frozen == 0 then a.x, a.z = a.x + k * dx, a.z + k * dz end
                    if b.frozen == 0 then b.x, b.z = b.x - k * dx, b.z - k * dz end
                end
            end
        end
    end
end

function B.Tick(s)
    local units, battle = s.units, s.battle
    s.reactions = nil
    battle.steps = battle.steps + 1
    local renewal = Buff.defs[Buff.RENEWAL]
    local pulse = battle.steps % (10 * renewal.period) == 0
    for side = 1, 2 do
        for i = 0, s.n do
            clear(battle[side][i].allies)
            clear(battle[side][i].enemies)
        end
    end
    for i = 1, #units do
        local u = units[i]
        u.protected, u.haste = false, false
        if pulse and u.buff == Buff.RENEWAL then
            local hp = u.hp
            u.hp = min(u.maxhp, u.hp + round(u.maxhp * renewal.value / 100))
            if observer then observer.heal(u, u.hp - hp, true) end
        end
        local zone = battle[u.side][u.zone]
        local list = u.enemy and zone.enemies or zone.allies
        list[#list + 1] = u
    end
    for i = 1, #units do
        local u = units[i]
        local zone = battle[u.side][u.zone]
        aura(u, u.enemy and zone.enemies or zone.allies)
    end
    for i = 1, #units do
        local u = units[i]
        local zones = battle[u.side]
        act(s, u, zones[u.zone], zones.king)
    end
    for side = 1, 2 do
        for i = 0, s.n do
            spread(battle[side][i].allies)
            spread(battle[side][i].enemies)
        end
    end
    -- All movement and attack decisions precede resolution, so an enemy
    -- frozen on this step does not lose an extra turn based on spawn order.
    for i = 1, #units do
        local u = units[i]
        if observer and (u.frost > 0 or u.chill > 0 or u.frozen > 0) then observer.control(u) end
        u.frost, u.exposed, u.weak = max(0, u.frost - 1), max(0, u.exposed - 1), max(0, u.weak - 1)
        E.Advance(u)
    end
    E.Delayed(battle, deal)
    for i = 1, #units do
        local u = units[i]
        if u.victim then
            local zone = battle[u.side][u.zone]
            swing(s, u, u.victim, u.enemy and zone.allies or zone.enemies)
            u.victim = nil
        end
    end
    local living, enemies = 0, 0
    for i = 1, #units do
        local u = units[i]
        if observer and u.pending > 0 then observer.settle(u) end
        u.hp, u.pending = max(0, u.hp - u.pending), 0
        if u.hp > 0 then
            u.killer = nil
            living = living + 1
            units[living] = u
            if u.enemy then
                enemies = enemies + 1
                if s.time <= 0 then
                    leak(s, u)
                    local king = battle[u.side].king
                    if observer then observer.timeout(u, king, min(king.hp, u.damage * 3)) end
                    king.hp = max(0, king.hp - u.damage * 3)
                end
            end
        elseif u.enemy then reward(s, u) end
    end
    for i = #units, living + 1, -1 do units[i] = nil end
    local over = enemies == 0 or s.time <= 0
    for side = 1, 2 do
        local hp = battle[side].king.hp
        s.teams[side].king.hp = hp
        if hp == 0 then over = true end
    end
    if over then
        if observer then observer.endWave(s) end
        s.battle = nil
    end
    return over
end
return B
