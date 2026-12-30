-- Exercise every card in the authoritative fixed-step simulation.
package.path = "tide_legion_td/scripts/?.lua;" .. package.path
local B, R, D, F = require("tlt_battle"), require("tlt_rules"), require("tlt_defs"), require("tlt_buffs")
local WATER, FIRE, ICE, THUNDER = 1, 2, 3, 4
local function round(value) return math.floor(value + .5) end

-- All four opposing lanes focus one target. Assign picks after sending.
do
    local s = R.New(4, 7)
    s.wave = 5
    local lane = s.teams[1].lanes[1]
    lane.board[1], lane.buff = {id=12, level=2}, F.AEGIS
    for i, id in ipairs({F.COLOSSUS, F.SWIFTNESS, F.ONSLAUGHT, F.FURY}) do
        assert(R.Act(s, 2, i, "send", 1, 1))
        s.teams[2].lanes[i].buff = id
    end
    -- An old save may have a send with no known origin.
    lane.incoming[5], lane.sources[5] = 1, 0
    local formation = D.Formation(D.waves[s.wave])
    B.Start(s)
    local sent, fixed, boss = {}, 0, false
    for _, u in ipairs(s.units) do
        if u.kind == "king" then assert(not u.buff and not u.aegis)
        elseif u.side == 2 then assert(not u.buff)
        elseif u.lane == 1 then
            if u.kind == "guard" then
                assert(u.buff == F.AEGIS and u.aegis == round(u.maxhp * .15))
                assert(u.hp == D.Stats(u.id, u.level) and not lane.board[1].buff)
            elseif u.kind == "creep" then
                assert(u.buff == F.COLOSSUS and u.maxhp == round(formation[u.role].hp * 1.12))
                assert(u.hp == u.maxhp)
                fixed, boss = fixed + 1, boss or u.boss
            else sent[#sent + 1] = u end
        end
    end
    assert(fixed == D.waves[s.wave].count and boss and #sent == 5)
    assert(sent[1].buff == F.COLOSSUS and not sent[2].buff and sent[3].buff == F.ONSLAUGHT)
    assert(sent[4].buff == F.FURY and not sent[5].buff)
    assert(math.abs(sent[3].speed - D.sends[1].speed / D.Pace * 1.15) < .00001)
    assert(#lane.incoming == 0 and #lane.sources == 0)
end

-- Use real deployed units while making attack timing and damage predictable.
local function duel(attack, defense, id)
    local s = R.New(2, 7)
    local lane = s.teams[1].lanes[1]
    lane.board[1], lane.buff = {id=id or 7, level=1}, defense
    s.teams[2].lanes[1].buff = attack
    B.Start(s)
    local guard, creeps = nil, {}
    for _, u in ipairs(s.units) do
        if u.side == 1 and u.lane == 1 and u.kind ~= "king" then
            if u.kind == "guard" then guard = u else creeps[#creeps + 1] = u end
            u.hp, u.maxhp, u.x, u.z = 5000, 5000, 0, 0
            u.speed, u.interval, u.cooldown = 0, 1000, 100000
            u.damage, u.damageType, u.armor = 100, "普通", "重甲"
        end
    end
    guard.x, s.units = 1, {guard, creeps[1]}
    return s, guard, creeps[1], creeps[2]
end
local function steps(s, n)
    for i = 1, n do assert(not B.Tick(s)) end
end
local function hit(s, u, element)
    u.element, u.cooldown = element, 0
    steps(s, 1)
end

do
    local s, g, v = duel(F.FURY, F.BULWARK)
    hit(s, v, FIRE)
    assert(g.hp == 5000 - 101)
    hit(s, v, THUNDER)
    assert(g.hp == 5000 - 101 * 2 - 81)
    local king = s.teams[1].king
    local hp = king.hp
    s.time = 0
    assert(B.Tick(s) and king.hp == hp - 300) -- no Fury on timeout
end
do
    local s, g, v, other = duel(F.EXECUTION, F.VALOR, 9)
    g.hp = 2000
    hit(s, v)
    assert(g.hp == 1900)
    hit(s, v)
    assert(g.hp == 1770)
    g.zone, v.zone, other.zone = 0, 0, 0
    other.x, s.units = -1.5, {g, v, other}
    hit(s, g)
    assert(v.hp == 4888 and other.hp == 4950) -- support at throne still has Valor
end
do
    local s, g, v = duel(F.RAPID_ASSAULT, F.SWIFTNESS, 10)
    g.skill, g.cooldown, v.cooldown = 5, 500, 500
    steps(s, 4)
    assert(g.cooldown == 52 and v.cooldown == 52 and g.skill == 1)
    steps(s, 1)
    assert(g.attack == 1 and v.attack == 1 and g.skill == 0)
end
do
    local s, g, v = duel(nil, F.AEGIS, 12)
    local opening = g.aegis
    g.damage, v.damage = 20, 45
    hit(s, v)
    assert(g.shield == 0 and g.aegis == opening - 5 and g.hp == 5000)
    v.damage = 20
    hit(s, v)
    assert(g.aegis == 0 and g.hp == 5000 + opening - 25)
    g.skill = 0
    steps(s, 1)
    assert(g.shield == 40 and g.aegis == 0)
end
do
    local s, g = duel(nil, F.RENEWAL)
    g.hp, g.frozen = 4500, 100
    steps(s, 49)
    assert(g.hp == 4500)
    steps(s, 1)
    assert(g.hp == 4650)
    g.hp = 4999
    steps(s, 50)
    assert(g.hp == 5000)
end

-- Only the extra damage scales, regardless of which side triggers it.
for _, offense in ipairs({false, true}) do
    for _, pair in ipairs({
        {FIRE,WATER,230}, {WATER,FIRE,165}, {ICE,FIRE,230}, {FIRE,ICE,165},
        {FIRE,THUNDER,204}, {ICE,THUNDER,152}, {WATER,ICE,100}, {WATER,THUNDER,146},
    }) do
        local s, source, target = duel(F.SURGE, F.RESONANCE)
        if offense then source, target = target, source end
        target.aura, target.auraTime = pair[1], 40
        hit(s, source, pair[2])
        assert(target.hp == 5000 - pair[3])
        if pair[1] == WATER and pair[2] == ICE then
            assert(target.frozen == 15 and target.freezeGuard == 35)
            steps(s, 15)
            assert(target.frozen == 0 and target.freezeGuard == 20)
        end
    end
end
do
    local s, g, v = duel(nil, F.RESONANCE)
    v.boss, v.aura, v.auraTime = true, ICE, 40
    hit(s, g, WATER)
    assert(v.frozen == 0 and v.chill == 25)
    g.hp, v.cooldown, v.aura, v.auraTime = 1, 0, WATER, 40
    hit(s, g, THUNDER)
    assert(g.hp == 0 and v.hp == 4900 - 146)
    steps(s, 10)
    assert(v.hp == 4900 - 146 - 46) -- delayed pulse retains the dead caster's bonus
end
print("buffcombat OK: all twelve cards, cross-lane sends, skill interactions, reactions, timeout")
