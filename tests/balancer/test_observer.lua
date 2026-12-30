-- Run from the workspace root in an isolated Lua 5.1 runtime.
package.path = "tests/balancer/?.lua;tide_legion_td/scripts/?.lua;" .. package.path
local O, B, R = require("observer"), require("tlt_battle"), require("tlt_rules")
local F = require("tlt_buffs")

local function guard(report, id)
    for _, row in ipairs(report.units) do
        if row.kind == "guard" and row.id == id then return row end
    end
    error("missing guard")
end

-- Separate all units without changing HP. Put only selected actors in
-- contact and time out the wave so the per-wave conservation check runs.
local function fixture(ids, buff)
    local s = R.New(1, 3)
    local lane = s.teams[1].lanes[1]
    lane.buff = buff
    for i, id in ipairs(ids) do lane.board[i] = {id=id, level=1} end
    O.start()
    B.Start(s)
    local gs, target = {}
    for i, u in ipairs(s.units) do
        u.x, u.z, u.speed = i * 20, 0, 0
        u.interval, u.cooldown, u.skill = 1000, 100000, 1000
        u.damageType, u.armor, u.element = "普通", "重甲", nil
        if u.kind == "guard" then
            u.x = 1 + #gs * 2
            gs[#gs+1] = u
        elseif u.kind == "creep" and u.side == 1 and not target then
            target, u.x = u, 0
        end
    end
    return s, gs[1], target, gs[2]
end

local function finish(s)
    s.time = 0
    assert(B.Tick(s))
    return O.stop()
end

do
    local s, g, v, other = fixture({7,9})
    local hp = v.hp
    g.damage, other.damage, g.cooldown, other.cooldown = 90, 30, 0, 0
    local result = finish(s)
    assert(v.hp == 0 and guard(result, 7).kills == 1)
    assert(guard(result, 7).damage == hp * .75 and guard(result, 9).damage == hp * .25)
    local timeout, kings = 0, 0
    for _, row in ipairs(result.units) do
        timeout = timeout + row.timeoutDamage
        if row.kind == "king" then kings = kings + row.taken end
    end
    assert(timeout == kings and timeout > 0)
end

do
    local s, g, v = fixture({12}, F.AEGIS)
    local opening = g.aegis
    g.skill, g.damage, v.cooldown, v.damage = 0, 20, 0, 45
    assert(not B.Tick(s))
    v.cooldown, v.damage = 0, 20
    local row = guard(finish(s), 12)
    assert(row.aegis == opening and row.shield == 40 + opening and row.taken == 25 - opening)
end

do
    local s, g, v = fixture({10})
    v.cooldown, v.damage = 0, 5
    assert(not B.Tick(s))
    g.skill = 0
    local row = guard(finish(s), 10)
    assert(row.healing == 5 and row.taken == 5)
end

do
    local s, g, v = fixture({7})
    g.damage, g.element, g.cooldown = 20, 1, 0
    v.aura, v.auraTime = 2, 40
    local result = finish(s)
    local r = result.reactions[1]
    assert(r.count == 1 and r.damage == 20 and guard(result, 7).damage == 40)
end

do
    local s, g, v = fixture({7})
    g.damage, g.element, g.cooldown = 5, 3, 0
    v.aura, v.auraTime = 1, 40
    for i = 1, 3 do assert(not B.Tick(s)) end
    local result = finish(s)
    local r = result.reactions[3]
    assert(r.count == 1 and r.control == .3 and guard(result, 7).control == .3)
end

do
    local s, g, v = fixture({7})
    g.damage, g.element, g.cooldown = 35, 4, 0
    v.aura, v.auraTime, v.damage, v.cooldown = 1, 40, 500, 0
    assert(not B.Tick(s) and g.hp == 0)
    for i = 1, 9 do assert(not B.Tick(s)) end
    local result = finish(s)
    assert(result.reactions[5].damage == 24 and guard(result, 7).damage == 59)
end

local function match(enabled)
    local s, log, count = R.New(4, 1), {}, 0
    local roster, bots = {{ai=true},{ai=true},{ai=true},{ai=true}}, {true,true,true,true}
    if enabled then O.start() end
    local function step(state)
        local ticks = 0
        while state.phase == "fight" do
            R.Step(state, .1, bots)
            ticks = ticks + 1
        end
        local a,b = state.teams[1], state.teams[2]
        return table.concat({ticks,a.leaks,b.leaks,a.king.hp,b.king.hp,state.winner or "-"}, "/")
    end
    while s.phase ~= "result" do
        R.OpenBuild(s, roster)
        R.Step(s, .1, bots)
        count = count + #s.units
        local expected
        if enabled and s.wave == 13 then
            O.pause()
            local copy = R.Load(R.Snapshot(s))
            R.Step(copy, .1, bots)
            expected = step(copy)
            O.resume()
        end
        local actual = step(s)
        if expected then assert(expected == actual) end
        log[#log+1] = actual
    end
    if enabled then
        local result = O.stop()
        for _, row in ipairs(result.units) do count = count - row.count end
        assert(count == 0)
        for _, reaction in ipairs(result.reactions) do assert(reaction.count > 0) end
    end
    return table.concat(log, "|")
end
assert(match(true) == match(false))
print("observer OK: effective HP, overkill, shields, bonus and delayed damage, control, timeouts and replay isolation")
