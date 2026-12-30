-- Run from the project root with Lua 5.1. No game process is required.
package.path = "tide_legion_td/scripts/?.lua;" .. package.path
local R = require("tlt_rules")
local D = require("tlt_defs")
local Buffs = require("tlt_buffs")
local function same(a, b)
    if type(a) ~= "table" then assert(a == b, tostring(a) .. " ~= " .. tostring(b)) return end
    for k, v in pairs(a) do same(v, b[k]) end
    for k in pairs(b) do assert(a[k] ~= nil) end
end
local function finishWave(s)
    local ticks = 0
    assert(s.phase == "fight")
    while s.phase == "fight" do
        R.Step(s, .1)
        ticks = ticks + 1
        assert(ticks <= D.FightLimit * 10)
    end
    return ticks
end

-- Hands, price calculations, deck restrictions and command validation.
local function checkHand(hand, previous)
    local seen, front, back, kept = {}, false, false, 0
    local elements, kinds = {}, 0
    for _, id in ipairs(hand) do
        assert(D.units[id] and not seen[id])
        seen[id] = true
        local element = D.units[id].element
        assert(D.elements[element])
        if not elements[element] then elements[element], kinds = true, kinds + 1 end
        front = front or id <= 3
        back = back or (id >= 7 and id <= 9)
        if previous and previous[id] then kept = kept + 1 end
    end
    assert(front and back and #hand == 6 and kept <= 3 and kinds >= 3)
    return seen
end
for seed = 1, 80 do
    local s = R.New(4, seed)
    for side, team in ipairs(s.teams) do
        for i, lane in ipairs(team.lanes) do
            assert(lane.rerollsUsed == 0 and #lane.board == 30)
            local seen = checkHand(lane.hand)
            for used = 0, 4 do
                assert(R.Act(s, side, i, "reroll", used))
                assert(lane.rerollsUsed == used + 1 and lane.gold == 250 - 20 * used)
                seen = checkHand(lane.hand, seen)
            end
            assert(not R.Act(s, side, i, "reroll", 5) and lane.gold == 170)
        end
    end
end
do
    local s = R.New(2, 42)
    local l = s.teams[1].lanes[1]
    local function go(...) return R.Act(s, 1, 1, ...) end
    l.gold = 2000
    for i, id in ipairs(l.hand) do assert(go("buy", i, id) and go("upgrade", i)) end
    local old = R.Snapshot(s).teams[1].lanes[1]
    l.gold = 0
    assert(go("reroll", 0) and l.gold == 0)
    same(old.board, l.board)
    local seen = checkHand(l.hand)
    for i, id in ipairs(old.hand) do
        if not seen[id] then
            l.gold = 500
            assert(not go("buy", 7, id))
            assert(go("move", i, 7) and go("upgrade", 7) and go("sell", 7))
        end
    end
    l.gold = 19
    local before = R.Snapshot(s)
    assert(not go("reroll", 1))
    same(before, s)
    l.gold = 20
    assert(go("ready") and not go("reroll", 1) and go("ready"))
    before = R.Snapshot(s)
    assert(not go("reroll") and not go("reroll", 0) and not go("reroll", 2))
    assert(not go("reroll", "1") and not go("reroll", 1.5))
    same(before, s)
    assert(go("reroll", 1) and l.gold == 0 and l.rerollsUsed == 2)
    local restored = R.Load(before)
    assert(R.Act(restored, 1, 1, "reroll", 1))
    same(s, restored)
    assert(s.teams[1].lanes[2].rerollsUsed == 0)
end
do
    -- The old flag is independent of prior recruiting, even on bot lanes.
    local s = R.New(2, 1)
    for _, team in ipairs(s.teams) do
        for i, lane in ipairs(team.lanes) do
            lane.rerollsUsed, lane.rerolled, lane.bought = nil, i == 2, true
        end
    end
    s = R.Load(s)
    for side, team in ipairs(s.teams) do
        for i, lane in ipairs(team.lanes) do
            assert(lane.rerollsUsed == i - 1 and lane.rerolled == nil)
            assert(R.Act(s, side, i, "reroll", i - 1))
            assert(lane.gold == (i == 1 and 250 or 230))
        end
    end
    same(s, R.Load(R.Snapshot(s)))
end
print("reroll OK: 3200 draws, 3+ elements, price, cap, stale requests, retained board and old saves")

-- Exhaust all possible starting hands. Either side should buy a front line,
-- a shooter and a reaction pair without spending wood or using a redraw.
do
    local checked, hand = 0, {}
    local function checkOpening()
        local front, back, types, n = false, false, {}, 0
        for _, id in ipairs(hand) do
            front = front or id <= 3
            back = back or (id >= 7 and id <= 9)
            local e = D.units[id].element
            if not types[e] then n = n + 1; types[e] = true end
        end
        if not (front and back and n >= 3) then return end
        local s = R.New(1, 73)
        local lane = s.teams[1].lanes[1]
        lane.hand = hand
        R.OpenBuild(s, {{ai = true}})
        local first, pair
        front, back = false, false
        for _, u in ipairs(lane.board) do
            if u then
                front = front or u.id <= 3
                back = back or (u.id >= 7 and u.id <= 9)
                local e = D.units[u.id].element
                first = first or e
                pair = pair or first ~= e
            end
        end
        assert(front and back and pair, table.concat(hand, ","))
        assert(lane.wood == 20 and lane.rerollsUsed == 0 and not lane.ready)
        checked = checked + 1
    end
    local function visit(start)
        if #hand == 6 then return checkOpening() end
        for id = start, #D.units - (5 - #hand) do
            hand[#hand + 1] = id
            visit(id + 1)
            hand[#hand] = nil
        end
    end
    visit(1)
    assert(checked == 752)
    print("AI opening OK: all "..checked.." legal hands cover both roles and two elements")
end
do
    local s = R.New(1, 42)
    local l = s.teams[1].lanes[1]
    local function go(...) return R.Act(s, 1, 1, ...) end
    assert(l.gold == 250 and l.wood == 20 and l.income == 40 and l.workers == 1)
    assert(go("reroll", 0) and not go("reroll", 0))
    local a, b = l.hand[1], l.hand[2]
    local start = R.Snapshot(s)
    assert(not go("buy", 1.5, a) and not go("buy", 31, a))
    assert(not go("buy", 1, 0/0) and not go("send", 0, 1))
    assert(not go("buy", 1, "1") and not go("sell", 0))
    assert(not go("king", 2) and not go("king", 4))
    assert(not R.Act(s, 3, 1, "ready") and not R.Act(s, 1, 2, "ready"))
    same(start, s)
    l.gold = 1000
    assert(go("buy", 1, a) and go("buy", 2, b) and not go("buy", 1, a))
    assert(go("move", 1, 2) and l.board[2].id == a and l.board[1].id == b)
    assert(go("upgrade", 2) and go("upgrade", 2) and not go("upgrade", 2))
    assert(go("sell", 2) and not l.board[2])
    assert(l.gold == 1000 - D.units[b].cost - D.units[a].cost * 4 + D.SellPrice(a, 3))
    assert(go("ready") and not go("sell", 1) and go("ready"))
    assert(go("send", 1, 1) and not go("send", 1, 1))
    assert(l.wood == 0 and l.income == 42 and l.sent == 1)
    l.gold, l.wood = 10000, 10000
    for i = 1, 9 do assert(go("worker")) end
    for i = 1, 5 do assert(go("tech")) end
    assert(not go("worker") and not go("tech") and D.Wood(l.workers, l.tech) == 400)
    for i = 1, 5 do assert(go("king", 1)) end
    assert(not go("king", 1))
    for i = 2, 6 do assert(go("send", i, 1)) end
    assert(l.income == 92)
    for i = 1, 6 do assert(go("send", i, 1)) end
    assert(D.MaxSends == 12 and #s.teams[2].lanes[1].incoming == 12)
    assert(not go("send", 1, 1) and l.income == 144 and l.sent == 12)
    R.Step(s, 59.9)
    assert(s.phase == "build" and s.time == .1 and s.teams[2].lanes[1].sent == 0)
    R.Step(s, .1)
    assert(s.phase == "fight" and not go("sell", 1) and s.teams[2].lanes[1].sent == 1)
end

-- The limit belongs to the receiving lane, including focused orders from
-- several players. Rejected orders must not charge wood or grant income.
do
    local s = R.New(4, 42)
    for i, lane in ipairs(s.teams[1].lanes) do
        lane.wood = 100
        for _ = 1, 3 do assert(R.Act(s, 1, i, "send", 1, 2)) end
    end
    local before = R.Snapshot(s)
    for i = 1, 4 do assert(not R.Act(s, 1, i, "send", 1, 2)) end
    same(before, s)
    assert(R.Act(s, 1, 1, "send", 1, 3) and R.Act(s, 2, 1, "send", 1, 2))
    assert(#s.teams[2].lanes[2].incoming == 12 and #s.teams[2].lanes[3].incoming == 1)
    same(s.teams[2].lanes[2].sources, {1,1,1,2,2,2,3,3,3,4,4,4})
    assert(#s.teams[1].lanes[2].incoming == 1)
end

-- Only the first send on boss waves may focus the weakest known lane.
-- Later sends rotate as usual. An occupied queue is shared across senders.
do
    local AI = require("tlt_ai")
    local function targetCounts(wave, leaks, queued, wood)
        local s = R.New(3, 77)
        s.wave = wave
        for side = 1, 2 do
            -- Keep the entire test budget available for reinforcement orders.
            s.teams[side].king.levels = { 0, D.MaxKingLevel, D.MaxKingLevel }
            for i, lane in ipairs(s.teams[side].lanes) do
                lane.leaks, lane.wood = leaks[i], wood
                for k = 1, queued[i] do lane.incoming[k], lane.sources[k] = 1, i end
            end
        end
        AI.Prepare(s, { true, true, true }, R.Act)
        local counts = {}
        for i = 1, 3 do
            local a, b = s.teams[1].lanes[i], s.teams[2].lanes[i]
            same(a.incoming, b.incoming)
            same(a.sources, b.sources)
            assert(#a.incoming <= D.MaxSends)
            counts[i] = #a.incoming
        end
        return counts
    end
    local leaks, empty = { 2, 7, 1 }, { 0, 0, 0 }
    same(targetCounts(9, leaks, empty, 20), { 1, 1, 1 })
    same(targetCounts(10, empty, empty, 20), { 1, 1, 1 })
    same(targetCounts(10, leaks, empty, 20), { 0, 3, 0 })
    same(targetCounts(10, leaks, { 0, 11, 0 }, 20), { 2, 12, 0 })
    same(targetCounts(10, leaks, { 12, 12, 12 }, 20), { 12, 12, 12 })
    -- 100 wood on a non-boss wave buys two reinforcements per lane.
    same(targetCounts(9, leaks, empty, 100), { 2, 2, 2 })
    same(targetCounts(10, leaks, empty, 100), { 1, 4, 1 })
end

-- A reload during battle must not double-charge either side or preserve
-- partial wave rewards. The same checkpoint reproduces the next build.
do
    local s = R.New(2, 77)
    local l = s.teams[1].lanes[1]
    assert(R.Act(s, 1, 1, "buy", 3, l.hand[1]) and R.Act(s, 1, 1, "reroll", 0))
    assert(R.Act(s, 1, 1, "reroll", 1))
    assert(R.Act(s, 1, 1, "send", 1, 2))
    assert(R.Act(s, 1, 1, "ready"))
    R.Step(s, .1)
    assert(s.phase == "build")
    R.Step(s, .1, { [2] = true })
    assert(s.phase == "fight" and s.teams[1].lanes[2].bought and not R.Act(s, 1, 1, "reroll", 2))
    R.Step(s, 10)
    local resumed = R.Load(R.Snapshot(s))
    assert(resumed.phase == "build" and resumed.prepared and not resumed.battle)
    assert(not R.Act(resumed, 1, 1, "ready") and not R.Act(resumed, 1, 1, "reroll", 2))
    R.Step(resumed, .1)
    finishWave(s)
    finishWave(resumed)
    same(s, resumed)
    local gold = l.gold
    assert(l.rerollsUsed == 2 and R.Act(s, 1, 1, "reroll", 2) and l.gold == gold - 20)
    assert(s.time == 40 and l.wood == 20 and l.income == 42 and l.sent == 1)
end

-- A cleared lane can intercept another lane's leaked enemies at the king.
do
    local s = R.New(2, 77)
    local l = s.teams[1].lanes[1]
    for cell = 1, 10 do l.board[cell] = { id = 7, level = 3 } end
    for i = 1, 2 do R.Act(s, 1, i, "ready") end
    R.Step(s, .1)
    finishWave(s)
    assert(l.support > 0 and l.leaks == 0 and s.teams[1].lanes[2].leaks == 7)
end

-- A stalemate timeout charges each surviving enemy once, even if marked as
-- leaked already. Equal damage in the same step gives a draw.
do
    local s = R.New(1, 1)
    for side = 1, 2 do
        s.teams[side].king.hp = 1
        R.Act(s, side, 1, "ready")
    end
    R.Step(s, .2)
    assert(s.teams[1].leaks == 6 and s.teams[2].leaks == 6)
    s.time = .1
    R.Step(s, .1)
    assert(s.winner == 0 and s.teams[1].leaks == 6 and s.teams[2].leaks == 6)
end

-- Verify that capped-wave scoring compares health percentages before leaks.
local function forced(wave, hp1, hp2, leaks1, leaks2, expected, maxhp1)
    local s = R.New(1, 123)
    s.wave = wave
    R.Step(s, .1, { true })
    for side = 1, 2 do
        s.battle[side].king.hp = side == 1 and hp1 or hp2
        s.teams[side].leaks = side == 1 and leaks1 or leaks2
    end
    if maxhp1 then s.teams[1].king.maxhp = maxhp1 end
    s.units = { s.battle[1].king, s.battle[2].king }
    R.Step(s, .1)
    assert(s.phase == "result" and s.winner == expected)
    local snapshot = R.Snapshot(s)
    R.Step(s, 60)
    same(s, snapshot)
end
forced(1, 0, 0, 2, 4, 0)
forced(1, 1, 0, 2, 4, 1)
forced(20, 50, 60, 0, 3, 2)
forced(20, 100, 80, 0, 3, 2, 3000)
forced(20, 50, 50, 1, 3, 1)
forced(20, 50, 50, 1, 1, 0)

-- Wave 19 has the largest fixed force. Exercise all 466 actors at once,
-- including both kings, with all boards and reinforcement queues full.
do
    local s = R.New(4, 99)
    s.wave = 19
    for side, team in ipairs(s.teams) do
        for index, lane in ipairs(team.lanes) do
            for i = 1, 30 do lane.board[i] = {id=(i-1)%12+1, level=3} end
            for i = 1, 12 do lane.incoming[i], lane.sources[i] = (i-1)%6+1, (i-1)%4+1 end
            local slot = Buffs.First(s, index, (side + index) % 2 == 0)
            assert(R.Act(s, side, index, "buff", slot, s.wave))
            assert(R.Act(s, side, index, "ready"))
        end
    end
    R.Step(s, .1)
    assert(s.phase == "fight" and #s.units == 466)
    local seen, enemies = {}, {0, 0}
    for _, u in ipairs(s.units) do
        assert(not seen[u.uid])
        seen[u.uid] = true
        if u.enemy then enemies[u.side] = enemies[u.side] + 1 end
    end
    assert(enemies[1] == 112 and enemies[2] == 112)
    finishWave(s)
end

-- Full four-lane simulation including all 20 waves and boss spawns.
do
    local s = R.New(4, 1)
    local duration = 0
    for wave = 1, 20 do
        assert(s.wave == wave and s.phase == "build")
        duration = duration + s.time
        R.Step(s, .1, { true, true, true, true })
        for _, team in ipairs(s.teams) do
            for index, lane in ipairs(team.lanes) do
                local offer = Buffs.Offer(s, index)
                assert(lane.buff == offer[1] or lane.buff == offer[2] or lane.buff == offer[3])
                assert(#lane.incoming == 0 and #lane.sources == 0)
            end
        end
        local bosses, seen = 0, {}
        for _, u in ipairs(s.units) do
            assert(not seen[u.uid] and u.maxhp > 0 and u.hp > 0)
            seen[u.uid] = true
            if u.boss then bosses = bosses + 1 end
        end
        assert(bosses == (wave % 5 == 0 and 8 or 0))
        duration = duration + finishWave(s) / 10
    end
    assert(s.phase == "result" and s.winner ~= nil and s.teams[1].leaks > 0)
    print(string.format("battle OK: 4 lanes, 20 waves, %.1f minutes with full preparations", duration / 60))
end
