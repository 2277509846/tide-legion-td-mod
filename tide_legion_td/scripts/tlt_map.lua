-- All play positions are in world units relative to the island's centre.
-- Tile is the sole exception: its inputs are integer offsets in turf tiles.
local M = { HALF = 20 }

local function direction(side)
    return side == 1 and 1 or -1
end

local function laneX(lane)
    return (lane - 2.5) * 25
end

function M.Spawn(side, lane)
    return laneX(lane), direction(side) * 4
end

function M.Cell(side, lane, cell)
    local col, row = (cell - 1) % 6, math.floor((cell - 1) / 6)
    return laneX(lane) + (col - 2.5) * 2.4, direction(side) * (26 + (row - 2) * 2.4)
end

function M.King(side)
    return 0, direction(side) * 55
end

function M.Lobby()
    return 0, 0
end

function M.Look(side, lane)
    if lane == 0 then return M.King(side) end
    return laneX(lane), direction(side) * 26
end

-- Clockwise from the barracks: lumber, reinforcements, throne upgrades.
local stations = { { -9.6, 26 }, { 9.6, 26 }, { 9.6, 33 }, { -9.6, 33 } }

function M.Station(lane, kind)
    local point = stations[kind]
    return laneX(lane) + point[1], point[2]
end

function M.InLane(lane, x, z)
    return type(lane) == "number" and lane >= 1 and lane <= 4 and lane % 1 == 0
        and z >= 16 and z <= 38 and math.abs(x - laneX(lane)) <= 12.25
end

-- Follow the coastline instead of treating the surrounding sea as arena.
local function land(x, z)
    return x <= 19 and z <= 19 and x + z <= 29
        and (x < 17 or z > 2) and (z < 19 or x < 5)
end

function M.Tile(tx, tz)
    local ax, az = math.abs(tx), math.abs(tz)
    if not land(ax, az) then return 0 end
    if not land(ax + 1, az) or not land(ax, az + 1) then return 2 end
    local x, z = ax * 4, az * 4
    if x + z <= 8 then return 4 end
    if x + math.abs(z - 56) <= 12 then return 4 end
    local lane = math.min(math.abs(x - 12.5), math.abs(x - 37.5))
    if z == 0 then return 6 end
    if z >= 20 and z <= 32 and lane < 8 then return tz > 0 and 5 or 7 end
    if z <= 32 and lane < 3 then return 3 end
    if z > 32 and z < 56 then
        local t = (56 - z) / 24
        if math.abs(x - 12.5 * t) <= 3 or math.abs(x - 37.5 * t) <= 4 then return 3 end
    end
    return 1
end

return M
