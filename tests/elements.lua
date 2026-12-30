-- Exercise the real fixed-step simulator, including unit skills and rewards.
package.path = "tide_legion_td/scripts/?.lua;" .. package.path
local B, R, D = require("tlt_battle"), require("tlt_rules"), require("tlt_defs")
local WATER, FIRE, ICE, THUNDER = 1, 2, 3, 4
for id, e in ipairs({3,2,1,1,4,4,3,3,2,1,2,4}) do assert(D.units[id].element == e) end
for id, e in ipairs({1,3,4,1,2,4}) do assert(D.sends[id].element == e) end

-- Normalize damage and cooldowns so individual attacks can be examined.
local function arena(id)
    local s = R.New(2, 7)
    local lane = s.teams[1].lanes[1]
    lane.board[1], lane.incoming = {id=id or 7, level=1}, {1,2,3,4,5,6}
    B.Start(s)
    local guard, creeps, sends = nil, {}, {}
    for _, u in ipairs(s.units) do
        if u.side == 1 and u.lane == 1 and u.kind ~= "king" then
            if u.kind == "guard" then guard = u
            elseif u.kind == "creep" then creeps[#creeps + 1] = u
            else sends[u.id] = u end
            u.hp, u.maxhp, u.x, u.z = 5000, 5000, 0, 0
            u.speed, u.interval, u.cooldown = 0, 1000, 100000
            u.damage, u.damageType, u.armor = 100, "普通", "重甲"
        end
    end
    guard.x, s.units = -1, {guard, creeps[1]}
    assert(guard.element == D.units[guard.id].element)
    for i, u in ipairs(creeps) do
        assert(u.element == s.wavePlan[1].order[i] and D.elements[u.element] and not u.aura)
    end
    for i, u in ipairs(sends) do assert(u.element == D.sends[i].element) end
    return s, guard, creeps, sends
end
local function steps(s, n)
    for i = 1, n do assert(not B.Tick(s)) end
end
local function hit(s, u, element)
    u.element, u.cooldown = element, 0
    steps(s, 1)
end

-- A back-row attacker can apply an element from five units away while
-- a melee fighter at the same location has to wait for contact.
do
    local s, g, c = arena()
    local melee, ranged = c[1], c[#c]
    assert(melee.role == "melee" and ranged.role == "ranged")
    s.units = {g, melee, ranged}
    g.x, melee.cooldown, ranged.cooldown = -5, 0, 0
    steps(s, 1)
    assert(ranged.attack == 1 and melee.attack == 0 and g.aura == ranged.element)
    g.x = -1
    steps(s, 1)
    assert(melee.attack == 1 and ranged.attack == 1)
end

-- Use the actual first wave's elements, without overriding either attack.
do
    local s, g, c = arena()
    local first, other = c[1]
    for _, u in ipairs(c) do
        if u.element ~= first.element then other = u break end
    end
    s.units = {g, first, assert(other)}
    first.cooldown = 0
    steps(s, 1)
    assert(g.aura == first.element and not s.reactions)
    other.cooldown = 0
    steps(s, 1)
    assert(not g.aura and #s.reactions == 1 and s.reactions[1].uid == g.uid)
end

for _, pair in ipairs({
    {FIRE,WATER,1,200}, {WATER,FIRE,1,150}, {ICE,FIRE,2,200}, {FIRE,ICE,2,150},
    {ICE,WATER,3,100}, {WATER,ICE,3,100}, {FIRE,THUNDER,4,180}, {THUNDER,FIRE,4,180},
    {WATER,THUNDER,5,135}, {THUNDER,WATER,5,135}, {ICE,THUNDER,6,140}, {THUNDER,ICE,6,140},
}) do
    local s, g, c = arena()
    local v = c[1]
    hit(s, g, pair[1])
    assert(v.aura == pair[1] and v.hp == 4900 and not s.reactions)
    hit(s, g, pair[2])
    local event = s.reactions[1]
    assert(#s.reactions == 1 and event.id == pair[3] and event.uid == v.uid)
    assert(event.x == v.x and event.z == v.z and v.hits == 2)
    assert(not v.aura and v.hp == 4900 - pair[4])
    steps(s, 1)
    assert(not s.reactions)
end

do
    local s, g, c = arena()
    hit(s, g, WATER)
    steps(s, 38)
    hit(s, g, WATER)
    assert(not s.reactions and c[1].auraTime == 40)
    steps(s, 39)
    assert(c[1].aura == WATER)
    hit(s, g, FIRE)
    assert(not s.reactions and c[1].aura == FIRE)
    hit(s, c[1], nil)
    assert(not g.aura and not s.reactions)
end

do
    -- Attacks planned on the same step still land in either spawn order.
    for _, reverse in ipairs({false, true}) do
        local s, g, _, sends = arena()
        local v = sends[4]
        s.units = reverse and {v,g} or {g,v}
        v.skill = 5
        hit(s, g, WATER)
        v.cooldown = 0
        hit(s, g, ICE)
        assert(v.frozen == 12 and v.attack == 1 and g.aura == WATER)
        v.cooldown, v.skill, v.speed, v.x = 0, 0, 1, 5
        steps(s, 6)
        assert(v.x == 5 and v.hp == 4800)
        v.x = 1
        steps(s, 6)
        assert(v.frozen == 0 and v.attack == 1 and v.hp == 4800 and v.freezeGuard == 20)
        steps(s, 1)
        assert(v.attack == 2 and v.hp == 5000)
        hit(s, g, WATER)
        hit(s, g, ICE)
        assert(v.frozen == 0 and not v.aura and not s.reactions)
        steps(s, 15)
        hit(s, g, WATER)
        assert(v.freezeGuard == 1)
        hit(s, g, ICE)
        assert(v.frozen == 12)
    end
end

do
    local s, g, c = arena()
    local v = c[1]
    v.boss = true
    hit(s, g, ICE)
    hit(s, g, WATER)
    assert(v.frozen == 0 and v.chill == 20)
    v.x, v.speed, v.cooldown = 4, 1, 5000
    steps(s, 1)
    assert(math.abs(v.x - 3.94) < .0001 and v.cooldown == 4940)
    v.frost = 10
    steps(s, 1)
    assert(math.abs(v.x - 3.885) < .0001 and v.cooldown == 4880)
    steps(s, 18)
    assert(v.cooldown == 3800 and v.chill == 0)
end

do
    local s, g, _, sends = arena(3)
    s.units = {g, sends[1]}
    g.hits, g.aura, g.auraTime, g.shield = 2, FIRE, 40, 50
    hit(s, sends[1], WATER)
    assert(g.hp == 5000 and g.shield == 50 and g.aura == FIRE and not s.reactions)
    hit(s, sends[1], WATER)
    assert(g.hp == 4850 and g.shield == 0 and not g.aura)
end

do
    local s, g, c = arena(9)
    local other = c[2]
    other.x, other.aura, other.auraTime = 1.6, WATER, 40
    s.units = {g,c[1],other}
    hit(s, g, FIRE)
    assert(c[1].aura == FIRE and other.hp == 4955 and other.aura == WATER and not s.reactions)
end

do
    local s, g, c = arena(6)
    local main, near, far, remote = c[1], c[2], c[3], c[4]
    s.units = {g,main,near,far,remote}
    main.aura, main.auraTime, g.hp = FIRE, 40, 1000
    near.x, near.shield, near.aura, near.auraTime = 3, 30, WATER, 40
    far.x, remote.zone = -3.1, 2
    hit(s, g, THUNDER)
    assert(main.hp == 4820 and g.hp == 1020 and #s.reactions == 1)
    assert(near.hp == 4950 and near.shield == 0 and near.aura == WATER)
    assert(far.hp == 5000 and remote.hp == 5000)
end

do
    local s, g, c = arena()
    local v = c[1]
    s.units, c[2].x = {g,v,c[2]}, 2
    hit(s, g, ICE)
    hit(s, g, THUNDER)
    assert(c[2].hp == 4960 and c[2].conduct == 40 and v.conduct == 40)
    hit(s, g, nil)
    assert(v.hp == 4640)
    g.damageType, v.armor = "穿刺", "奥术"
    hit(s, g, nil)
    assert(v.hp == 4520)
    g.damageType, v.armor = "魔法", "轻甲"
    hit(s, g, nil)
    assert(v.hp == 4420)
    steps(s, 37)
    assert(v.conduct == 0)
end

do
    -- A support unit dies on casting. Its delayed kill still pays its lane
    -- once, with no retargeting when an initial victim dies or changes zone.
    local s, g, c = arena()
    local v, a, b, far = c[1], c[2], c[3], c[4]
    local lane = s.teams[1].lanes[2]
    s.units = {g,v,far,a,b}
    for _, u in ipairs(s.units) do u.zone = 0 end
    g.x, g.hp, g.lane = 0, 1, 2
    v.hp, v.cooldown, v.aura, v.auraTime = 170, 0, WATER, 40
    a.x, b.x, far.x, a.hp = 1.4, -1.4, 2.8, 30
    hit(s, g, THUNDER)
    assert(g.hp == 0 and v.hp == 35 and a.hp == 0 and b.hp == 4965 and far.hp == 5000)
    assert(lane.kills == 1 and lane.support == 1 and lane.gold == 255)
    b.zone = 1
    steps(s, 9)
    assert(v.hp == 35)
    steps(s, 1)
    assert(v.hp == 0 and b.hp == 4965 and far.hp == 5000 and #s.battle.shocks == 0)
    assert(lane.kills == 2 and lane.support == 2 and lane.gold == 260 and lane.wood == 20)
end

do
    -- No attachment to the king and no area damage from nearby reactions.
    local s, g, _, sends = arena()
    local k, v = s.battle[1].king, sends[3]
    g.zone, v.zone, k.x, k.z, k.cooldown = 0, 0, 1, 0, 100000
    s.units = {k,v}
    local hp = k.hp
    hit(s, v, THUNDER)
    assert(not k.aura and k.hp == hp - 100)
    s.units, g.x, g.hp, g.aura, g.auraTime = {k,g,v}, -.5, 1, FIRE, 40
    hit(s, v, THUNDER)
    assert(g.hp == 0 and k.hp == hp - 100)
    assert(s.reactions[1].uid == g.uid and s.reactions[1].x == g.x)
end
print("elements OK: 12 ordered pairs, timers, immunity, area hits, shields, support and delayed rewards")
