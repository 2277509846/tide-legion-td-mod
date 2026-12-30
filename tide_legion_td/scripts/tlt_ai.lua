-- The computer and disconnected players use the same validated commands.
-- Targeting uses only past leaks and the number of open reinforcement slots.
local D = require("tlt_defs")
local Buffs = require("tlt_buffs")
local AI = {}
local slots = {
    { 3, 4, 2, 5, 1, 6, 9, 10, 8, 11, 7, 12 },
    { 15, 16, 14, 17, 13, 18, 21, 22, 20, 23, 19, 24, 27, 28, 26, 29, 25, 30 },
}

local function recruit(lane, wave, act)
    local count, front, back, total = {}, 0, 0, 0
    local elements, kinds = {}, 0
    for cell = 1, 30 do
        local u = lane.board[cell]
        if u then
            count[u.id] = (count[u.id] or 0) + 1
            local element = D.units[u.id].element
            if not elements[element] then
                elements[element], kinds = true, kinds + 1
            end
            if u.id <= 3 then front = front + 1
            elseif u.id >= 7 and u.id <= 9 then back = back + 1 end
            total = total + 1
        end
    end
    local best, choice = 0
    local target = D.waves[wave]
    local rangedCost = math.huge
    for _, id in ipairs(lane.hand) do
        if id >= 7 and id <= 9 then rangedCost = math.min(rangedCost, D.units[id].cost) end
    end
    for _, id in ipairs(lane.hand) do
        local d = D.units[id]
        local row = d.range > 2 and 2 or 1
        local n = count[id] or 0
        local score = 10 * D.Multiplier(d.attack, target.armor) / (1 + .55 * n)
        if id >= 10 then score = score * (total < 3 and .25 or 1) end
        if id <= 3 and (front == 0 or front * 4 < total) then score = score + 35 end
        if id >= 7 and id <= 9 and back * 3 < total then score = score + 25 end
        -- Prefer an opening tank that can react with an available shooter.
        -- Otherwise complete the pair using another role before stacking.
        if total == 0 and id <= 3 then
            for _, other in ipairs(lane.hand) do
                if other >= 7 and other <= 9 and D.units[other].element ~= d.element then
                    score = score + 5
                    break
                end
            end
        elseif kinds == 1 and not elements[d.element] then
            score = score + 35
            -- A tank and its only shooter may share an element. Leave
            -- enough gold to field the shooter after buying a third role.
            if front > 0 and back == 0 and d.cost + rangedCost <= lane.gold then
                score = score + 12
            end
        end
        if d.cost <= lane.gold and score > best then
            for _, cell in ipairs(slots[row]) do
                if not lane.board[cell] then
                    best, choice = score, { "buy", cell, id }
                    break
                end
            end
        end
    end
    if front > 0 and back > 0 and total >= 3 then
        for cell = 1, 30 do
            local u = lane.board[cell]
            if u then
                local cost = D.UpgradeCost(u.id, u.level)
                if cost and cost <= lane.gold then
                    local d = D.units[u.id]
                    local score = (10 - (u.level - 1) * 2) * D.Multiplier(d.attack, target.armor)
                    if u.id <= 3 then score = score + 1 end
                    if u.id >= 10 then score = score * .65 end
                    if score > best then best, choice = score, { "upgrade", cell } end
                end
            end
        end
    end
    return choice and act(choice[1], choice[2], choice[3])
end

local function destination(lanes, start, focus)
    -- On boss waves, direct just the first send at the leakiest open lane.
    -- Rotating the starting point also breaks equal-score ties fairly.
    local best, leaks
    for offset = 0, #lanes - 1 do
        local i = (start + offset - 1) % #lanes + 1
        local lane = lanes[i]
        if #lane.incoming < D.MaxSends then
            if not focus then return i end
            if not best or lane.leaks > leaks then best, leaks = i, lane.leaks end
        end
    end
    return best
end

function AI.Develop(s, side, index, perform)
    local lane, wave = s.teams[side].lanes[index], s.wave
    if lane.ready or lane.developedWave == wave then return end
    -- Saved with the ledger to make resume and lock-in idempotent.
    lane.developedWave = wave
    local function act(op, a, b)
        return perform(s, side, index, op, a, b)
    end
    local targetWorkers = math.min(9, 1 + math.floor(wave * .65))
    if lane.workers < targetWorkers and wave < 17 then
        act("worker")
    elseif lane.tech < math.floor(wave / 4) and wave < 16 then
        act("tech")
    end
    while recruit(lane, wave, act) do end
end

local function prepare(s, side, index, perform, defend)
    local team, opponent = s.teams[side], s.teams[3 - side]
    local lane, wave = team.lanes[index], s.wave
    if lane.ready then return end
    AI.Develop(s, side, index, perform)
    -- Spend wood only once the human commanders have finished their orders.
    local function act(op, a, b)
        return perform(s, side, index, op, a, b)
    end
    if not lane.buff then
        local slot = Buffs.First(s, index, not (defend or lane.leakedLastWave))
        if slot then act("buff", slot, wave) end
    end
    local king = team.king
    local reinforce = king.hp < king.maxhp * .85
    if D.waves[wave].boss or reinforce then
        local stat = reinforce and 1 or 2
        if king.levels[stat] == D.MaxKingLevel then stat = 3 end
        act("king", stat)
    end
    local start = index + math.floor(wave / 3)
    for k = 1, D.MaxSends do
        local target = destination(opponent.lanes, start, k == 1 and D.waves[wave].boss)
        if not target then break end
        local id = #D.sends
        while id > 1 and D.sends[id].cost > lane.wood do id = id - 1 end
        if not act("send", id, target) then break end
    end
    act("ready")
end

function AI.Prepare(s, bots, perform)
    -- Sample both kings before any AI can buy a health upgrade.
    local defend = {}
    for side, team in ipairs(s.teams) do
        defend[side] = team.king.hp < team.king.maxhp * .85
    end
    for i = 1, s.n do
        if bots and bots[i] then prepare(s, 1, i, perform, defend[1]) end
        prepare(s, 2, i, perform, defend[2])
    end
end
return AI
