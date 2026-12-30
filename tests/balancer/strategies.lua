-- Isolated test VM only. The production AI still makes all unmodified
-- decisions, in its original turn order. Every order goes through R.Act.
local D = require("tlt_defs")
local AI = require("tlt_ai")
local Buffs = require("tlt_buffs")
local S = {}
local kinds = {
    economy=true, defense=true, send=true, burst=true, king=true,
    attackbuff=true, defensebuff=true,
}

local function destination(lanes, start, focus)
    local best
    for offset = 0, #lanes - 1 do
        local i = (start + offset - 1) % #lanes + 1
        if #lanes[i].incoming < D.MaxSends then
            if not focus then return i end
            if not best or lanes[i].leaks > lanes[best].leaks then best = i end
        end
    end
    return best
end

local function spend(name, s, side, index, perform)
    local team = s.teams[side]
    local lane, enemy = team.lanes[index], s.teams[3 - side].lanes
    if name == "burst" and not D.waves[s.wave].boss then return end
    if name == "king" then
        -- Raise all three stats evenly. Save up for the next upgrade,
        -- and resume buying reinforcements once the throne is complete.
        local levels = team.king.levels
        for _ = 1, D.MaxKingLevel * 3 do
            local stat = 1
            for j = 2, 3 do if levels[j] < levels[stat] then stat = j end end
            if levels[stat] >= D.MaxKingLevel then break end
            if not perform(s, side, index, "king", stat) then return end
        end
    end
    for _ = 1, D.MaxSends * s.n do
        local target = destination(enemy, index + math.floor(s.wave / 3), name == "burst")
        if not target then break end
        local best
        for id, unit in ipairs(D.sends) do
            if unit.cost <= lane.wood and (not best or unit.cost > D.sends[best].cost) then
                best = id
            end
        end
        if not best or not perform(s, side, index, "send", best, target) then break end
    end
end

function S.install(name, side, lane)
    assert(kinds[name] and (side == 1 or side == 2) and lane >= 0 and lane <= 4
        and lane % 1 == 0, "无效策略或路线")
    assert(not S.installed, "同一模拟环境只能使用一种测试策略")
    S.installed = true
    local function selected(team, index)
        return team == side and (lane == 0 or index == lane)
    end
    local develop, prepare = AI.Develop, AI.Prepare
    if name == "economy" or name == "defense" then
        AI.Develop = function(s, team, index, perform)
            local owner = s.teams[team].lanes[index]
            if not selected(team, index) or owner.ready or owner.developedWave == s.wave then
                return develop(s, team, index, perform)
            end
            local function invest()
                -- At most one of each per wave. Leave the final wave's
                -- gold for recruitment as there is no subsequent payout.
                if s.wave < #D.waves then
                    perform(s, team, index, "worker")
                    perform(s, team, index, "tech")
                end
            end
            if name == "economy" then invest() end
            develop(s, team, index, function(state, t, i, op, a, b)
                if op == "worker" or op == "tech" then return false end
                return perform(state, t, i, op, a, b)
            end)
            if name == "defense" then invest() end
        end
    else
        AI.Prepare = function(s, bots, perform)
            prepare(s, bots, function(state, team, index, op, a, b)
                if selected(team, index) then
                    if name == "attackbuff" or name == "defensebuff" then
                        if op == "buff" then
                            a = assert(Buffs.First(state, index, name == "attackbuff"))
                        end
                    elseif op == "king" or op == "send" then
                        return false
                    elseif op == "ready" then
                        spend(name, state, team, index, perform)
                    end
                end
                return perform(state, team, index, op, a, b)
            end)
        end
    end
end
return S
