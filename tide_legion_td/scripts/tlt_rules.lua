-- This module and its dependencies use no DST globals. The master simulation
-- owns the state. Clients can request actions, never supply balances or stats.
local D = require("tlt_defs")
local B = require("tlt_battle")
local AI = require("tlt_ai")
local Waves = require("tlt_waves")
local Buffs = require("tlt_buffs")
local R = {}

local function valid(v, max)
    return type(v) == "number" and v >= 1 and v <= max and v % 1 == 0
end

-- Park-Miller: all intermediate results are exact Lua 5.1 doubles.
local function draw(lane)
    local cards, pool = {}, {}
    local function random(n)
        lane.rng = (lane.rng * 16807) % 2147483647
        return 1 + lane.rng % n
    end
    local front, ranged = random(3), 6 + random(3)
    cards[1], cards[2] = front, ranged
    for id = 1, #D.units do
        if id ~= front and id ~= ranged then pool[#pool + 1] = id end
    end
    -- Reserve the last slots for missing elements while limiting repeats.
    -- The pool contains three units per element and at most three old cards
    -- remain excluded when the repeat cap has been reached.
    local prior = {}
    for _, id in ipairs(lane.hand or {}) do prior[id] = 1 end
    local kept = (prior[front] or 0) + (prior[ranged] or 0)
    local elements, kinds = {}, 0
    local function include(id)
        local element = D.units[id].element
        if not elements[element] then
            elements[element], kinds = true, kinds + 1
        end
    end
    include(front)
    include(ranged)
    for i = 3, 6 do
        local needNew = 3 - kinds >= 7 - i
        repeat
            cards[i] = table.remove(pool, random(#pool))
        until (kept < 3 or not prior[cards[i]]) and (not needNew or not elements[D.units[cards[i]].element])
        include(cards[i])
        kept = kept + (prior[cards[i]] or 0)
    end
    table.sort(cards)
    lane.hand = cards
end

function R.New(n, seed)
    assert(valid(n, 4), "invalid lane count")
    seed = math.floor(seed or 1) % 2147483646
    local s = { n = n, seed = seed, wave = 1, phase = "build", time = D.FirstBuildTime, teams = {}, units = {} }
    s.wavePlan = Waves.Generate(seed)
    Buffs.Begin(s)
    for side = 1, 2 do
        local levels = { 0, 0, 0 }
        local hp = D.KingStats(n, 1, levels)
        local team = { lanes = {}, king = { hp = hp, maxhp = hp, levels = levels }, leaks = 0 }
        s.teams[side] = team
        for index = 1, n do
            local lane = {
                gold = 250, wood = 20, income = 40, workers = 1, tech = 0,
                rng = 1 + (seed + side * 2053 + index * 1381) % 2147483646,
                board = {}, incoming = {}, sources = {}, rerollsUsed = 0, bought = false, ready = false,
                kills = 0, leaks = 0, sent = 0, support = 0,
            }
            for cell = 1, 30 do lane.board[cell] = false end
            draw(lane)
            team.lanes[index] = lane
        end
    end
    return s
end

local function defaultBuff(s, index, lane)
    if not lane.buff then
        local _, id = Buffs.First(s, index, false)
        lane.buff = id
    end
end

-- Older checkpoints tracked a single free draw. Purchases never count as draws.
function R.Load(s)
    if not s then return end
    -- Pre-2.4 saves may be locked at the start of a battle. Backfill here,
    -- before either the first preview or the first replayed attack.
    s.wavePlan = s.wavePlan or Waves.Generate(s.seed)
    -- Pre-2.6 saves did not record the owner of each send. If orders are
    -- already locked or a sender is unknown, finish this wave as before.
    local skip = s.prepared and not s.buffOffers
    for _, team in ipairs(s.teams) do
        for _, lane in ipairs(team.lanes) do
            lane.rerollsUsed = lane.rerollsUsed or (lane.rerolled and 1 or 0)
            lane.rerolled = nil
            lane.sources = lane.sources or {}
            for i = 1, #lane.incoming do
                if not valid(lane.sources[i], s.n) then
                    lane.sources[i], skip = 0, true
                end
            end
        end
    end
    if skip or not s.buffOffers then Buffs.Begin(s, skip or s.phase == "result") end
    for _, team in ipairs(s.teams) do
        for i, lane in ipairs(team.lanes) do
            if skip then lane.buff = nil
            elseif lane.ready and not s.prepared then defaultBuff(s, i, lane) end
        end
    end
    return s
end

local function inHand(hand, id)
    for i = 1, #hand do if hand[i] == id then return true end end
    return false
end

function R.Act(s, side, index, op, a, b)
    if s.phase ~= "build" or s.prepared then return false, "仅准备期可操作" end
    if not valid(side, 2) or not valid(index, s.n) then return false, "无效路线" end
    local team = s.teams[side]
    local lane = team.lanes[index]
    local board = lane.board
    if op == "ready" then
        lane.ready = not lane.ready
        if lane.ready then defaultBuff(s, index, lane) end
        return true
    end
    if lane.ready then return false, "请先取消就绪" end
    if op == "buff" then
        local cards = Buffs.Offer(s, index)
        if b ~= s.wave or not cards or not valid(a, #cards) then return false, "本波增益选择无效" end
        lane.buff = cards[a]
    elseif op == "buy" then
        if not valid(a, 30) or board[a] then return false, "请选择空格" end
        if not valid(b, #D.units) or not inHand(lane.hand, b) then return false, "兵种不在手牌中" end
        local cost = D.units[b].cost
        if lane.gold < cost then return false, "金币不足" end
        board[a] = { id = b, level = 1 }
        lane.gold, lane.bought = lane.gold - cost, true
    elseif op == "move" or op == "sell" or op == "upgrade" then
        if not valid(a, 30) or not board[a] then return false, "请先选择守军" end
        local u = board[a]
        if op == "move" then
            if not valid(b, 30) or b == a then return false, "请选择另一格" end
            board[a], board[b] = board[b], board[a]
        elseif op == "sell" then
            lane.gold = lane.gold + D.SellPrice(u.id, u.level)
            board[a] = false
        else
            local cost = D.UpgradeCost(u.id, u.level)
            if not cost then return false, "守军已满级" end
            if lane.gold < cost then return false, "金币不足" end
            lane.gold, u.level = lane.gold - cost, u.level + 1
        end
    elseif op == "worker" or op == "tech" then
        local cost
        if op == "worker" then cost = D.WorkerCost(lane.workers)
        else cost = D.TechCost(lane.tech) end
        if not cost then return false, "已达上限" end
        if lane.gold < cost then return false, "金币不足" end
        lane.gold = lane.gold - cost
        if op == "worker" then lane.workers = lane.workers + 1
        else lane.tech = lane.tech + 1 end
    elseif op == "king" then
        if not valid(a, 3) then return false, "无效强化" end
        local king = team.king
        local cost = D.KingCost(a, king.levels[a])
        if not cost then return false, "国王已满级" end
        if lane.wood < cost then return false, "木材不足" end
        lane.wood = lane.wood - cost
        king.levels[a] = king.levels[a] + 1
        local hp = D.KingStats(s.n, s.wave, king.levels)
        king.hp, king.maxhp = king.hp + hp - king.maxhp, hp
    elseif op == "send" then
        if not valid(a, #D.sends) or not valid(b, s.n) then return false, "无效增援或路线" end
        local def = D.sends[a]
        local target = s.teams[3 - side].lanes[b]
        local queue = target.incoming
        if #queue + def.count > D.MaxSends then return false, "目标路线本波增援已满" end
        if lane.wood < def.cost then return false, "木材不足" end
        lane.wood = lane.wood - def.cost
        lane.income, lane.sent = lane.income + def.income, lane.sent + def.count
        for i = 1, def.count do
            local slot = #queue + 1
            queue[slot], target.sources[slot] = a, index
        end
    elseif op == "reroll" then
        -- The displayed count doubles as a hand revision. Even two different
        -- RPC serials sent for one hand cannot charge the following draw.
        if a ~= lane.rerollsUsed then return false, "手牌已更新，请确认后重抽" end
        local cost = D.RerollCost(lane.rerollsUsed)
        if not cost then return false, "本局重抽次数已用尽" end
        if lane.gold < cost then return false, "金币不足" end
        draw(lane)
        lane.gold, lane.rerollsUsed = lane.gold - cost, lane.rerollsUsed + 1
    else
        return false, "无效操作"
    end
    return true
end

-- Start permanent AI construction early enough for players to inspect and
-- take over the board. Human disconnects are handled only at the deadline.
function R.OpenBuild(s, roster)
    if s.phase ~= "build" or s.prepared then return end
    for i = 1, s.n do
        if roster[i].ai then AI.Develop(s, 1, i, R.Act) end
        AI.Develop(s, 2, i, R.Act)
    end
end

local function copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, item in pairs(v) do out[k] = copy(item) end
    return out
end

function R.Snapshot(s)
    -- A wave saved in progress restarts from the locked lineups and queues.
    -- No temporary units, payouts, leak counts or partial damage are persisted.
    local snapshot = copy(s.checkpoint or s)
    snapshot.reactions = nil
    return snapshot
end

local function allReady(s, bots)
    for i = 1, s.n do
        if not (bots and bots[i]) and not s.teams[1].lanes[i].ready then return false end
    end
    return true
end

local function finish(s)
    local a, b = s.teams[1], s.teams[2]
    local deadA, deadB = a.king.hp <= 0, b.king.hp <= 0
    for side, team in ipairs(s.teams) do
        local opening = s.checkpoint.teams[side].lanes
        for i, lane in ipairs(team.lanes) do
            lane.leakedLastWave = lane.leaks > opening[i].leaks
            lane.buff = nil
        end
    end
    s.buffOffers = nil
    s.checkpoint, s.units, s.prepared = nil, {}, nil
    if deadA or deadB then
        s.winner = deadA and deadB and 0 or (deadA and 2 or 1)
    elseif s.wave == #D.waves then
        local ratio = a.king.hp * b.king.maxhp - b.king.hp * a.king.maxhp
        if ratio == 0 then ratio = b.leaks - a.leaks end
        s.winner = ratio == 0 and 0 or (ratio > 0 and 1 or 2)
    end
    if s.winner ~= nil then
        s.phase, s.time = "result", 0
        return
    end
    for side = 1, 2 do
        local team = s.teams[side]
        local king = team.king
        local _, _, heal = D.KingStats(s.n, s.wave, king.levels)
        king.hp = math.min(king.maxhp, king.hp + heal)
        for i = 1, s.n do
            local lane = team.lanes[i]
            lane.gold = lane.gold + lane.income
            lane.wood = lane.wood + D.Wood(lane.workers, lane.tech)
            lane.ready = false
        end
    end
    s.wave, s.phase, s.time = s.wave + 1, "build", D.BuildTime
    Buffs.Begin(s)
end

local function tick(s, bots)
    s.time = math.max(0, math.floor(s.time * 10 + .5) - 1) / 10
    if s.phase == "build" then
        s.reactions = nil
        if not s.prepared then
            if s.time > 0 and not allReady(s, bots) then return end
            AI.Prepare(s, bots, R.Act)
            -- An online commander may have let the timer expire without
            -- clicking Ready. The locked replay must keep the same choice.
            for i, lane in ipairs(s.teams[1].lanes) do defaultBuff(s, i, lane) end
            s.prepared, s.time = true, 0
        end
        s.checkpoint = R.Snapshot(s)
        s.phase, s.time = "fight", D.FightLimit
        B.Start(s)
    elseif B.Tick(s) then
        finish(s)
    end
end

function R.Step(s, dt, bots)
    if s.phase == "result" then return end
    local total = (s.remainder or 0) + dt * 10
    local steps = math.floor(total + .000001)
    s.remainder = math.max(0, total - steps)
    for _ = 1, steps do
        tick(s, bots)
        if s.phase == "result" then return end
    end
end
return R
