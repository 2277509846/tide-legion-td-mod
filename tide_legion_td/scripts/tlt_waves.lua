-- Fixed enemies share their element order across all lanes on both sides.
-- This stream is local to match creation and never advances a player's hand.
local D = require("tlt_defs")
local Waves = {}

function Waves.Generate(seed)
    local rng = 1 + ((seed or 1) + 104729) % 2147483646
    local function random(n)
        rng = (rng * 48271) % 2147483647
        return 1 + rng % n
    end
    local function shuffle(list)
        for i = #list, 2, -1 do
            local j = random(i)
            list[i], list[j] = list[j], list[i]
        end
    end

    local deck, plan = {}, {}
    for a = 1, #D.elements - 1 do
        for b = a + 1, #D.elements do deck[#deck + 1] = {a, b} end
    end
    for i, wave in ipairs(D.waves) do
        local pos = 1 + (i - 1) % #deck
        if pos == 1 then
            local previous = deck[#deck]
            shuffle(deck)
            if i > 1 and deck[1] == previous then
                local j = 1 + random(#deck - 1)
                deck[1], deck[j] = deck[j], deck[1]
            end
        end
        local a, b = deck[pos][1], deck[pos][2]
        local na = math.floor(wave.count / 2)
        if wave.count % 2 == 1 and random(2) == 1 then na = na + 1 end
        local order = {}
        for j = 1, wave.count do order[j] = j <= na and a or b end
        shuffle(order)
        -- The last fixed spawn is the boss on boss waves. Reinforcements
        -- arrive after this row and always use their own catalogue entry.
        plan[i] = {
            order = order,
            preview = {a=a, b=b, na=na, nb=wave.count-na, boss=wave.boss and order[wave.count] or nil},
        }
    end
    return plan
end

return Waves
