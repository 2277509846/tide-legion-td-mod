local map = require("tlt_map")
local name = "TLT_TideIsland"

local function island()
    local ground = {}
    -- Positioned ocean layouts invert the row axis. The half-tile offset
    -- puts the anchor at the centre of the middle tile, even on odd layouts.
    for z = map.HALF, -map.HALF, -1 do
        local row = {}
        for x = -map.HALF, map.HALF do
            row[#row + 1] = map.Tile(x, z)
        end
        ground[#ground + 1] = row
    end
    return {
        type = GLOBAL.LAYOUT.STATIC,
        disable_transform = true,
        min_dist_from_land = 8,
        ground = ground,
        ground_types = {
            WORLD_TILES.GRASS, WORLD_TILES.PEBBLEBEACH, WORLD_TILES.ROAD,
            WORLD_TILES.BRICK, WORLD_TILES.LAVAARENA_FLOOR, WORLD_TILES.ROCKY, WORLD_TILES.LAVAARENA_FLOOR,
        },
        layout = { tlt_anchor = { { x = .5, y = -.5 } } },
        add_topology = {
            room_id = "StaticLayoutIsland:" .. name,
            tags = { "RoadPoison", "nohunt", "nohasslers", "not_mainland", "tlt_island" },
        },
    }
end

AddLevelPreInitAny(function(level)
    local options = level.overrides
    if level.location ~= "forest" or not options or not options.has_ocean
        or options.task_set ~= "default" then return end
    require("map/layouts").Layouts[name] = island()
    level.ocean_prefill_setpieces = level.ocean_prefill_setpieces or {}
    if not level.ocean_prefill_setpieces[name] then
        level.ocean_prefill_setpieces[name] = { count = 1 }
        -- If the island cannot fit, use DST's normal bounded seed retries.
        level.required_prefabs = level.required_prefabs or {}
        table.insert(level.required_prefabs, "tlt_anchor")
    end
end)
