-- No engine objects. Verify both the schedule and what actually spawns.
package.path = "tide_legion_td/scripts/?.lua;" .. package.path
local B, D = require("tlt_battle"), require("tlt_defs")
local R, Waves = require("tlt_rules"), require("tlt_waves")
local M = require("tlt_map")

local function sequence(plan)
    local rows = {}
    for i, wave in ipairs(plan) do rows[i] = table.concat(wave.order) end
    return table.concat(rows, "/")
end

local moreA, moreB = false, false
for seed = 1, 120 do
    local plan, seen, previous = Waves.Generate(seed)
    assert(#plan == 20)
    for i, row in ipairs(plan) do
        local w, p = D.waves[i], row.preview
        if (i-1) % 6 == 0 then seen = {} end
        assert(D.elements[p.a] and D.elements[p.b] and p.a < p.b)
        local key = p.a * 10 + p.b
        assert(not seen[key] and key ~= previous)
        seen[key], previous = true, key
        assert(#row.order == w.count and math.abs(p.na - p.nb) <= 1)
        local na, nb = 0, 0
        for _, element in ipairs(row.order) do
            if element == p.a then na = na + 1
            elseif element == p.b then nb = nb + 1
            else error("third element in fixed wave") end
        end
        assert(p.na == na and p.nb == nb and na > 0 and nb > 0)
        moreA, moreB = moreA or na > nb, moreB or nb > na
        assert(p.boss == (w.boss and row.order[w.count] or nil))
    end
end
assert(moreA and moreB)

-- A saved schedule wins over regeneration. A legacy checkpoint without
-- one gets the same order as a fresh match even after paid rerolls.
do
    local random = math.random
    math.random = function() error("wave generation consumed world RNG") end
    local s = R.New(4, 924)
    local expected = sequence(s.wavePlan)
    assert(expected == sequence(R.New(1, 924).wavePlan))
    assert(expected ~= sequence(R.New(4, 925).wavePlan))
    assert(R.Act(s, 1, 1, "reroll", 0) and R.Act(s, 1, 1, "reroll", 1))
    s.wave = 15
    R.Step(s, .1, {true,true,true,true})
    R.Step(s, 8)
    local old, saved = R.Snapshot(s), R.Snapshot(s)
    local rng = old.teams[1].lanes[1].rng
    assert(old.prepared and sequence(old.wavePlan) == expected and old.wavePlan ~= s.wavePlan)
    old.wavePlan = nil
    saved.seed = 925
    for _, checkpoint in ipairs({old,saved}) do
        local restored = R.Load(checkpoint)
        assert(restored.teams[1].lanes[1].rng == rng and sequence(restored.wavePlan) == expected)
        R.Step(restored, .1)
        R.Step(restored, 8)
        assert(#restored.units == #s.units)
        for i, u in ipairs(s.units) do
            local v = restored.units[i]
            assert(u.uid == v.uid and u.element == v.element and u.aura == v.aura and u.hp == v.hp)
            assert(u.role == v.role and u.x == v.x and u.z == v.z)
        end
    end
    math.random = random
end

for i, w in ipairs(D.waves) do
    local s, counts = R.New(4, 345), {}
    s.wave = i
    local plan = s.wavePlan[i]
    local f = D.Formation(w)
    local normal = w.count - (w.boss and 1 or 0)
    assert(f.ranged.count == math.floor(normal/3+.5) and f.melee.count == normal-f.ranged.count)
    assert(f.melee.range == 1.7 and f.ranged.range == 6)
    assert(f.melee.hp == math.floor(w.hp*1.15+.5) and f.ranged.hp == math.floor(w.hp*.70+.5))
    assert(f.melee.damage == f.ranged.damage and f.melee.damage == math.floor(w.damage*.77+.5))
    if w.boss then
        assert(f.boss.count == 1 and f.boss.range == w.range and f.boss.hp == math.floor(w.hp*4.5+.5))
        assert(f.boss.damage == math.floor(w.damage*2.5*.73+.5))
    else assert(not f.boss) end
    for side, team in ipairs(s.teams) do
        counts[side] = {}
        for lane, data in ipairs(team.lanes) do
            data.incoming = {1,2,3,4,5,6,1,2,3,4,5,6}
            counts[side][lane] = {creep=0, send=0, melee=0, ranged=0, boss=0, rows={}}
        end
    end
    B.Start(s)
    for _, u in ipairs(s.units) do
        assert(not u.aura)
        local count = counts[u.side][u.lane]
        if u.enemy then
            local sx, sz = M.Spawn(u.side, u.lane)
            assert(u.z * sz > 0 and math.abs(u.x - sx) <= 5)
            local row = count.rows[u.z] or {offset=0}
            assert(not row[u.x])
            row[u.x], row.offset = true, row.offset + u.x - sx
            count.rows[u.z] = row
            local depth = math.abs(u.z)
            if u.kind == "send" then
                assert(depth < count.back)
            elseif u.role == "ranged" then
                assert(depth < count.front)
                count.back = math.min(depth, count.back or depth)
            else
                count.front = math.min(depth, count.front or depth)
            end
        end
        if u.kind == "king" then
            local _, damage = D.KingStats(4, i, {0,0,0})
            assert(not u.element and u.damage == damage)
        elseif u.kind == "creep" then
            count.creep = count.creep + 1
            count[u.role] = count[u.role] + 1
            assert(u.id == i and u.element == plan.order[count.creep])
            assert(u.boss == (w.boss and count.creep == w.count))
            assert(u.boss == (u.role == "boss") and u.armor == w.armor and u.damageType == w.attack)
            local stats = f[u.role]
            assert(u.damage == stats.damage and u.damage == math.floor(u.damage))
            assert(u.hp == stats.hp and u.range == stats.range)
            if u.boss then assert(u.element == plan.preview.boss) end
        else
            assert(u.kind == "send" and count.creep == w.count)
            count.send = count.send + 1
            local def = D.sends[(count.send - 1) % 6 + 1]
            assert(u.element == def.element and u.damage == math.floor(w.damage * def.damage + .5))
        end
    end
    for _, lanes in ipairs(counts) do
        for _, count in ipairs(lanes) do
            assert(count.creep == w.count and count.send == 12)
            assert(count.melee == f.melee.count and count.ranged == f.ranged.count)
            assert(count.boss == (w.boss and 1 or 0))
            for _, row in pairs(count.rows) do assert(row.offset == 0) end
        end
    end
end
print("waves OK: 120 seeds, 8 matching mixed formations, boss, 12 sends and checkpoint replay")
