-- Wave choices, owner tracking, AI decisions and save compatibility.
package.path = "tide_legion_td/scripts/?.lua;" .. package.path
local R = require("tlt_rules")
local Buffs = require("tlt_buffs")
local function closeFight(s)
    assert(s.phase == "fight")
    s.units = {s.battle[1].king, s.battle[2].king}
    R.Step(s, .1)
    for _, team in ipairs(s.teams) do
        for _, lane in ipairs(team.lanes) do assert(not lane.buff) end
    end
    assert(s.phase == "build")
end

-- Dealing independently of the world RNG also keeps hands and waves stable.
do
    local previous, seen = math.random, {}
    math.random = function() error("world RNG used for buffs") end
    for seed = 1, 50 do
        for wave = 1, 20 do
            for lane = 1, 4 do
                local cards = Buffs.Options(seed, wave, lane)
                assert(table.concat(cards, ",") == table.concat(Buffs.Options(seed, wave, lane), ","))
                assert(#cards == 3)
                local unique, roles = {}, {}
                for _, id in ipairs(cards) do
                    assert(not unique[id])
                    unique[id], seen[id], roles[Buffs.defs[id].offense] = true, true, true
                end
                assert(roles[true] and roles[false])
            end
        end
    end
    math.random = previous
    assert(#Buffs.defs == 12)
    for id = 1, 12 do assert(seen[id]) end
end

do
    local s = R.New(2, 663)
    local lane = s.teams[1].lanes[1]
    local cards, rng = Buffs.Offer(s, 1), lane.rng
    local function act(...) return R.Act(s, 1, 1, ...) end
    for _, slot in ipairs({0, 4, -1, 1.2, "1", 0/0}) do assert(not act("buff", slot, 1)) end
    assert(not act("buff", 1) and not act("buff", 1, 2) and not lane.buff)
    for slot = 1, 3 do
        assert(act("buff", slot, 1) and lane.buff == cards[slot])
        assert(not s.teams[2].lanes[1].buff)
        assert(R.Act(s, 2, 1, "buff", slot, 1) and s.teams[2].lanes[1].buff == cards[slot])
        s.teams[2].lanes[1].buff = nil
    end
    assert(lane.gold == 250 and lane.wood == 20 and lane.rng == rng)
    assert(act("ready") and not act("buff", 1, 1) and lane.buff == cards[3])
    assert(act("ready") and act("buff", 1, 1))
    assert(act("reroll", 0) and Buffs.Offer(s, 1) == cards and lane.buff == cards[1])
    assert(R.Act(s, 1, 2, "ready"))
    local _, defense = Buffs.First(s, 2, false)
    assert(s.teams[1].lanes[2].buff == defense)
    local copy = R.Snapshot(s)
    copy.seed = copy.seed + 1 -- the saved offer wins over regeneration
    local loaded = R.Load(copy)
    assert(table.concat(Buffs.Offer(loaded, 1), ",") == table.concat(cards, ","))
    assert(loaded.teams[1].lanes[1].buff == cards[1])
    R.Step(s, s.time)
    assert(s.phase == "fight" and lane.buff == cards[1] and not act("buff", 2, 1))
    closeFight(s)
    assert(s.wave == 2 and not act("buff", 3, 1) and not lane.buff)
    _, defense = Buffs.First(s, 1, false)
    R.Step(s, s.time)
    assert(lane.buff == defense and s.checkpoint.teams[1].lanes[1].buff == defense)
end

-- Bots delay their pick until the deadline. Losing a player does not undo
-- their pick, and a new player can take a developed AI board without one.
do
    local s = R.New(4, 132)
    local bots = {true, true, true, true}
    local home, away = s.teams[1], s.teams[2]
    R.OpenBuild(s, {{ai=true},{ai=true},{ai=true},{ai=true}})
    for _, team in ipairs(s.teams) do
        for _, lane in ipairs(team.lanes) do assert(lane.bought and not lane.buff) end
    end
    local defense, id = Buffs.First(s, 1, false)
    assert(R.Act(s, 1, 1, "buff", defense, 1))
    -- Even the last bot should defend after the first repairs the king.
    home.king.hp = home.king.maxhp * .85
    away.king.hp = away.king.maxhp * .84
    away.lanes[1].wood = 60
    R.Step(s, .1, bots)
    assert(home.lanes[1].buff == id and Buffs.defs[home.lanes[2].buff].offense)
    assert(away.king.hp > .85 * away.king.maxhp)
    for _, lane in ipairs(away.lanes) do assert(not Buffs.defs[lane.buff].offense) end
    home.lanes[2].leaks = 3
    closeFight(s)
    R.Step(s, .1, bots)
    for i, lane in ipairs(home.lanes) do assert(Buffs.defs[lane.buff].offense == (i ~= 2)) end
    closeFight(s)
    R.Step(s, .1, bots)
    assert(home.lanes[2].leaks == 3 and Buffs.defs[home.lanes[2].buff].offense)
end

-- Orders from three owners focus on one lane before their final picks.
-- Check both the original deployment and the locked checkpoint replay.
do
    local s = R.New(3, 19)
    s.wave = 5
    Buffs.Begin(s)
    s.buffOffers = {{1,7,9},{3,10,2},{5,8,11}}
    local target = s.teams[2].lanes[3]
    for i, lane in ipairs(s.teams[1].lanes) do
        assert(R.Act(s, 1, i, "buy", 1, lane.hand[1]))
        assert(R.Act(s, 1, i, "buff", 2, 5))
        assert(R.Act(s, 1, i, "send", 1, 3))
        if i < 3 then assert(R.Act(s, 1, i, "buff", 1, 5)) end
        assert(R.Act(s, 1, i, "ready"))
        assert(R.Act(s, 2, i, "ready"))
    end
    assert(table.concat(target.sources, ",") == "1,2,3")
    local function verify(state)
        assert(not R.Act(state, 1, 1, "buff", 2, 5))
        R.Step(state, .1)
        local count, bosses = 0, 0
        local expected = {1,3}
        for _, u in ipairs(state.units) do
            if u.kind == "guard" then
                assert(u.buff == (u.lane == 3 and 8 or nil))
            elseif u.kind == "send" then
                count = count + 1
                assert(u.side == 2 and u.lane == 3 and u.buff == expected[count])
            elseif u.kind == "creep" and u.side == 2 then
                if u.boss then bosses = bosses + 1 end
                assert(u.buff == expected[u.lane])
            else
                assert(not u.buff)
            end
        end
        assert(count == 3 and bosses == 3)
        assert(#state.teams[2].lanes[3].sources == 0)
    end
    verify(s)
    local replay = R.Load(R.Snapshot(s))
    assert(replay.prepared and table.concat(replay.teams[2].lanes[3].sources, ",") == "1,2,3")
    verify(replay)
end

-- Existing saves with no orders can offer cards immediately. A locked wave
-- or unknown sender must instead finish without buffs, even across reloads.
do
    local function legacy(s)
        s.buffWave, s.buffOffers = nil, nil
        for _, team in ipairs(s.teams) do
            for _, lane in ipairs(team.lanes) do lane.buff, lane.sources = nil, nil end
        end
        return R.Load(s)
    end
    local s = R.New(1, 456)
    assert(R.Act(s, 1, 1, "ready"))
    legacy(s)
    assert(Buffs.Offer(s, 1) and not Buffs.defs[s.teams[1].lanes[1].buff].offense)
    R.Step(s, .1)
    local locked = legacy(R.Snapshot(s))
    local open = R.New(1, 456)
    assert(R.Act(open, 1, 1, "send", 1, 1))
    legacy(open)
    assert(open.teams[2].lanes[1].sources[1] == 0)
    for _, saved in ipairs({locked, open}) do
        local state = R.Load(R.Snapshot(saved))
        assert(not Buffs.Offer(state, 1) and not R.Act(state, 1, 1, "buff", 1, 1))
        R.Step(state, .1, {true})
        for _, u in ipairs(state.units) do assert(not u.buff) end
        closeFight(state)
        assert(Buffs.Offer(state, 1) and R.Act(state, 1, 1, "buff", 1, 2))
    end
end
print("buffs OK: 4000 offers, validation, ready/timeout, AI, senders, replay and old saves")
