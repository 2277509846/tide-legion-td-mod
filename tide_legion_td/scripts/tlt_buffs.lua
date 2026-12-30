-- These numeric IDs are persisted and sent to clients. One offer is shared
-- by the two opposing commanders, but each chooses independently.
local Buffs = {
    FURY=1, RAPID_ASSAULT=2, COLOSSUS=3, ONSLAUGHT=4, EXECUTION=5, SURGE=6,
    VALOR=7, SWIFTNESS=8, BULWARK=9, AEGIS=10, RENEWAL=11, RESONANCE=12,
}
Buffs.defs = {
    [Buffs.FURY]          = {offense=true,  icon="spear",             value=12},
    [Buffs.RAPID_ASSAULT] = {offense=true,  icon="lightninggoathorn", value=12},
    [Buffs.COLOSSUS]      = {offense=true,  icon="redgem",            value=12},
    [Buffs.ONSLAUGHT]     = {offense=true,  icon="cane",              value=15},
    [Buffs.EXECUTION]     = {offense=true,  icon="nightsword",        value=30, threshold=40},
    [Buffs.SURGE]         = {offense=true,  icon="purplegem",         value=30, control=25},
    [Buffs.VALOR]         = {offense=false, icon="ruins_bat",         value=12},
    [Buffs.SWIFTNESS]     = {offense=false, icon="yellowamulet",      value=12},
    [Buffs.BULWARK]       = {offense=false, icon="armormarble",       value=10},
    [Buffs.AEGIS]         = {offense=false, icon="armorruins",        value=15},
    [Buffs.RENEWAL]       = {offense=false, icon="healingstaff",      value=3, period=5},
    [Buffs.RESONANCE]     = {offense=false, icon="opalpreciousgem",   value=30, control=25},
}

-- This small independent stream does not advance the world RNG, the hand
-- stream or the saved element sequence. The opposing side is not a seed.
function Buffs.Options(seed, wave, index)
    -- Reserve five draws per lane per wave in one match stream. Reseeding
    -- by a linear wave offset makes the first card cycle predictably.
    local rng = 1 + (seed or 1) % 2147483646
    local offset = ((wave - 1) * 4 + index - 1) * 5
    for _ = 1, offset + 3 do rng = rng * 48271 % 2147483647 end
    local function random(n)
        rng = rng * 48271 % 2147483647
        return 1 + rng % n
    end
    local attack, defense = random(6), 6 + random(6)
    local extra = random(10)
    if extra >= attack then extra = extra + 1 end
    if extra >= defense then extra = extra + 1 end
    local cards = {attack, defense, extra}
    for i = 3, 2, -1 do
        local j = random(i)
        cards[i], cards[j] = cards[j], cards[i]
    end
    return cards
end

function Buffs.Begin(s, disabled)
    s.buffWave, s.buffOffers = s.wave, nil
    if disabled then return end
    s.buffOffers = {}
    for i = 1, s.n do s.buffOffers[i] = Buffs.Options(s.seed, s.wave, i) end
end

function Buffs.Offer(s, index)
    if s.buffWave ~= s.wave then Buffs.Begin(s) end
    return s.buffOffers and s.buffOffers[index]
end

-- Order is already shuffled. Picking the first matching slot gives the AI
-- a deterministic tie-break and gives players a predictable ready default.
function Buffs.First(s, index, offense)
    local cards = Buffs.Offer(s, index)
    if cards then
        for slot, id in ipairs(cards) do
            if Buffs.defs[id].offense == offense then return slot, id end
        end
    end
end

return Buffs
