local Map = require("tlt_map")
local T = require("tlt_locale")
local V = {}

function V.Notify(game, player, text)
    if game.sendAlert then game.sendAlert(player,T.Code(text))
    elseif player.components.talker then player.components.talker:Say(T(text)) end
end

function V.Register(env)
    local G = env.GLOBAL
    G.STRINGS.NAMES.TLT_GATE = T("潮汐之门")
    G.STRINGS.CHARACTERS.GENERIC.DESCRIBE.TLT_GATE = T("右键登岛，和同伴一起守卫王座。")
    for kind, name in ipairs({ "兵营", "伐木场", "发兵营地", "王座祭坛" }) do
        G.STRINGS.NAMES["TLT_STATION_" .. kind] = T(name)
    end
    local enter = env.AddAction("TLT_ENTER", T("登上潮汐岛"), function(act)
        local game = G.TheWorld.components.tlt_game
        if not game or not act.target or act.target ~= game.gate then return false end
        return game:Enter(act.doer)
    end)
    enter.rmb, enter.distance, enter.priority = true, 2.5, 5
    enter.silent_fail, enter.invalid_hold_action = true, true
    env.AddComponentAction("SCENE", "inspectable", function(inst, player, actions, right)
        if right and inst:HasTag("tlt_gate") and not player:HasTag("playerghost")
            and not player:HasTag("tlt_visitor") then
            table.insert(actions, enter)
        end
    end)
    for _, sg in ipairs({ "wilson", "wilson_client" }) do
        env.AddStategraphActionHandler(sg, G.ActionHandler(enter, "doshortaction"))
    end
end

local function place(prefab, x, z)
    local inst = SpawnPrefab(prefab)
    inst.Transform:SetPosition(x, 0, z)
    return inst
end

local function decorate(game)
    place("tlt_blue_rune", game.cx, game.cz)
    game.stations = {}
    for lane = 1, 4 do
        local row = {}
        for kind = 1, 4 do
            local x, z = Map.Station(lane, kind)
            local station = place("tlt_station_" .. kind, game.cx + x, game.cz + z)
            station:AddTag("tlt_lane_" .. lane)
            row[kind] = station
        end
        game.stations[lane] = row
    end
    for side = 1, 2 do
        local sign = side == 1 and 1 or -1
        local colour = side == 1 and "tlt_blue_" or "tlt_red_"
        for lane = 1, 4 do
            local x, z = Map.Spawn(side, lane)
            place(colour .. "rune", game.cx + x, game.cz + z)
        end
        -- Keep the raised flags between lanes, clear of units and grid cells.
        for x = -50, 50, 25 do
            place(colour .. "flag", game.cx + x, game.cz + sign * 23)
        end
        for _, x in ipairs({ -23, 0, 23 }) do
            place(colour .. "rune", game.cx + x, game.cz + sign * 40)
        end
        for _, x in ipairs({ -8, 8 }) do
            place(colour .. "flag", game.cx + x, game.cz + sign * 57)
        end
    end
end

local ignore = { "INLIMBO", "FX", "NOBLOCK", "NOCLICK", "player", "inventoryitem" }
local function free(pt)
    return TheWorld.Map:IsLandTileNoDocksAtPoint(pt.x, 0, pt.z)
        and not TheWorld.Map:IsPointNearHole(pt)
        and #TheSim:FindEntities(pt.x, 0, pt.z, 1.8, nil, ignore) == 0
end

local function gateSite(postern)
    local origin = postern:GetPosition()
    for radius = 7, 22, 3 do
        local offset = FindWalkableOffset(origin, 0, radius, 24, true, false, free)
        if offset then return origin + offset end
    end
end

local function move(player, x, z)
    local c = player.components
    if c.locomotor then c.locomotor:Stop() end
    if c.playercontroller then
        c.playercontroller:ResetRemoteController()
        c.playercontroller:RemotePausePrediction(5)
    end
    player.Physics:Teleport(x, 0, z)
    player:SnapCamera()
end

function V.Inside(game, player)
    if not game.cx or not player:IsValid() or player:GetCurrentPlatform() then return false end
    local x, _, z = player.Transform:GetWorldPosition()
    local tx = math.floor((x - game.cx) / 4 + .5)
    local tz = math.floor((z - game.cz) / 4 + .5)
    return Map.Tile(tx, tz) ~= 0 and game.inst.Map:IsLandTileNoDocksAtPoint(x, 0, z)
end

local function live(player)
    local health = player.components.health
    return health and not health:IsDead() and not player:HasTag("playerghost")
        and not player:HasTag("INLIMBO") and player.Physics ~= nil
end

-- Save only primitive values. In particular, inventory stays on the player
-- and perishable timers keep running throughout a visit.
local function snapshot(player)
    local c = player.components
    local x, _, z = player.Transform:GetWorldPosition()
    local age = c.oldager
    return {
        x = x, z = z,
        targetable = not player:HasTag("notarget") or player:HasTag("spawnprotection"),
        showInventory = c.inventory and c.inventory.isopen and c.inventory.isvisible,
        hunger = c.hunger and c.hunger.current, resumeHunger = c.hunger and not c.hunger:IsPaused(),
        sanity = c.sanity and c.sanity.current,
        temperature = c.temperature and c.temperature:GetCurrent(),
        moisture = c.moisture and c.moisture:GetMoisture(),
        age = age and { year = age.year_timer, damage = age.damage_remaining, rate = age.damage_per_second },
        fullmoon = player.fullmoontriggered,
    }
end

-- Use a reversible, per-wearer multiplier. The item's own on/off state,
-- fuel amount and all modifiers from other sources stay untouched.
local function protectFuel(player, inventory)
    local tracked = player._tlt_fuel or {}
    local slots = inventory and inventory.equipslots or {}
    for slot, item in pairs(tracked) do
        if item ~= slots[slot] then
            local fuel = item:IsValid() and item.components.fueled
            if fuel then fuel.rate_modifiers:RemoveModifier(player, "tlt_visitor") end
            tracked[slot] = nil
        end
    end
    for slot, item in pairs(slots) do
        local fuel = item.components.fueled
        if fuel and not tracked[slot] then
            fuel.rate_modifiers:SetModifier(player, 0, "tlt_visitor")
            tracked[slot] = item
        end
    end
    player._tlt_fuel = inventory and tracked or nil
end

-- Scope the extra immunity to island ground on every damage check, even
-- between guard ticks. Leave normal invincibility and its timers untouched.
local function shield(game, player)
    local c = player.components
    local health = c.health
    local base = health.IsInvincible
    local state = { health = health, original = rawget(health, "IsInvincible") }
    player._tlt_shield = state
    state.check = function(self)
        return base(self) or (player._tlt_shield == state and V.Inside(game, player))
    end
    health.IsInvincible = state.check
    -- Ignore late ground clicks while the remote player's HUD is loading.
    -- The stock handler can synthesize WALKTO even with a blocked picker.
    local pc = c.playercontroller
    if pc and pc.OnRemoteLeftClick then
        state.pc, state.previousClick = pc, rawget(pc, "OnRemoteLeftClick")
        local original = pc.OnRemoteLeftClick
        state.groundClick = function(controller, ...)
            if player._tlt_shield ~= state then return original(controller, ...) end
        end
        pc.OnRemoteLeftClick = state.groundClick
    end
    if c.locomotor then
        state.hopping = c.locomotor.allow_platform_hopping
        c.locomotor:SetAllowPlatformHopping(false)
    end
    if c.mightiness and not c.mightiness:IsPaused() then
        state.resumeMight = true
        c.mightiness:Pause()
    end
end

local function protect(game, player, data)
    local c = player.components
    if not player:HasTag("notarget") then player:AddTag("notarget") end
    if c.inventory and c.inventory.isvisible then c.inventory:Hide() end
    protectFuel(player, c.inventory)
    if c.hunger and not c.hunger:IsPaused() then c.hunger:Pause() end
    if c.wereness then player.fullmoontriggered = true end
    if player._tlt_visit then return end
    player._tlt_visit = data
    shield(game, player)
    player:AddTag("tlt_visitor")
    if c.playeractionpicker then c.playeractionpicker:PushBlockAllActionsFilter(player, "tlt_visitor") end
    if c.grue then c.grue:AddImmunity("tlt_visitor") end
    if c.moisture then player:StopUpdatingComponent(c.moisture) end
    -- Wanda redirects health deltas to her clock before invincibility is
    -- checked. Suspend that clock and restore its queued damage on exit.
    if c.oldager then player:StopUpdatingComponent(c.oldager) end
end

local function release(player, data)
    if not player._tlt_visit then return end
    local c = player.components
    local state = player._tlt_shield
    player._tlt_visit, player._tlt_shield = nil, nil
    if state.health.IsInvincible == state.check then state.health.IsInvincible = state.original end
    if state.pc and state.pc.OnRemoteLeftClick == state.groundClick then
        state.pc.OnRemoteLeftClick = state.previousClick
    end
    if c.locomotor and live(player) then c.locomotor:SetAllowPlatformHopping(state.hopping) end
    if c.mightiness and state.resumeMight then c.mightiness:Resume() end
    protectFuel(player, nil)
    player:RemoveTag("tlt_visitor")
    if data.targetable then player:RemoveTag("notarget") end
    if c.playeractionpicker then c.playeractionpicker:PopBlockAllActionsFilter(player, "tlt_visitor") end
    if c.grue then c.grue:RemoveImmunity("tlt_visitor") end
    if c.hunger and data.resumeHunger and c.hunger:IsPaused() then c.hunger:Resume() end
    if c.moisture and not c.moisture:IsForceDry() then player:StartUpdatingComponent(c.moisture) end
    if c.oldager then player:StartUpdatingComponent(c.oldager) end
    if c.wereness then player.fullmoontriggered = TheWorld.state.isfullmoon and data.fullmoon or nil end
    if not live(player) then return end
    if c.inventory and data.showInventory then c.inventory:Show() end
    if c.hunger and data.hunger then c.hunger:SetCurrent(data.hunger, true) end
    if c.sanity and data.sanity then c.sanity:SetCurrent(data.sanity) end
    if c.temperature and data.temperature then c.temperature:SetTemperature(data.temperature) end
    if c.moisture and data.moisture then c.moisture:SetMoistureLevel(data.moisture) end
    if c.oldager and data.age then
        c.oldager.year_timer = data.age.year
        c.oldager.damage_remaining = data.age.damage
        c.oldager.damage_per_second = data.age.rate
        player.player_classified.oldager_yearpercent:set(data.age.year)
    end
end

local function landing(game, data)
    if data and data.x and data.z then
        local pt = Vector3(data.x, 0, data.z)
        if free(pt) then return pt end
    end
    if game.gate and game.gate:IsValid() then
        local origin = game.gate:GetPosition()
        local offset = FindWalkableOffset(origin, 0, 2.5, 12, true, false, free)
        return offset and origin + offset or origin
    end
    if game.postern and game.postern:IsValid() then return game.postern:GetPosition() end
    if data and data.x and data.z then return Vector3(data.x, 0, data.z) end
end

function V.Leave(game, player, data)
    if not player or not player:IsValid() or not data then return end
    local pt = landing(game, data)
    release(player, data)
    if pt and player.Physics then move(player, pt.x, pt.z) end
end

local function validView(side, lane)
    return (side == 1 or side == 2) and type(lane) == "number"
        and lane >= 0 and lane <= 4 and lane % 1 == 0
end

local function watch(game, player, data)
    local x, z = Map.Lobby()
    if validView(data.side, data.lane) then
        if data.side == 1 and data.lane > 0 then
            x, z = Map.Station(data.lane, 1)
            x = x + 1.9
        else
            x, z = Map.Look(data.side, data.lane)
        end
    end
    move(player, game.cx + x, game.cz + z)
end

function V.Watch(game, player, side, lane)
    local data = player._tlt_visit
    if not data or not V.Inside(game, player) or not validView(side, lane) then return false, "观战位置无效" end
    data.side, data.lane = side, lane
    watch(game, player, data)
    return true
end

function V.Restore(game, player, data)
    if not game.cx or not game.gate or not game.gate:IsValid() then return false, "潮汐岛尚未开放" end
    if not data or not live(player) then return false, "请先复活再登岛" end
    if not game.state then data.side, data.lane = nil, nil end
    watch(game, player, data)
    protect(game, player, data)
    return true
end

function V.Enter(game, player)
    if not live(player) then return nil, "请先复活再登岛" end
    if not game.gate or not game.gate:IsValid() or player:GetDistanceSqToInst(game.gate) > 16 then
        return nil, "请靠近潮汐之门"
    end
    local c = player.components
    if player._tlt_visit or player:GetCurrentPlatform() or (c.rider and c.rider:IsRiding())
        or (c.wereness and c.wereness:GetPercent() > 0) or (c.inventory and c.inventory:IsHeavyLifting()) then
        return nil, "请先下船、下坐骑、放下重物并恢复人形"
    end
    if c.inventory and c.inventory:GetActiveItem() then return nil, "请先收好手中的物品" end
    local data = snapshot(player)
    local ok, reason = V.Restore(game, player, data)
    if not ok then return nil, reason end
    return data
end

local function guard(game)
    for _, player in ipairs(AllPlayers) do
        if player:IsValid() and player.userid and not player:HasTag("INLIMBO") then
            local data = game.visits[player.userid]
            if player._tlt_visit and data then
                if not live(player) or not V.Inside(game, player) then
                    game:Leave(player)
                else
                    protect(game, player, data)
                end
            elseif not data and player._tlt_visit then
                V.Leave(game, player, player._tlt_visit)
            elseif not data and player.Physics and V.Inside(game, player) then
                -- Boats may sail past the island. A landing without a seat is
                -- returned to the gate without granting any visitor powers.
                local pt = landing(game)
                if pt then
                    move(player, pt.x, pt.z)
                    V.Notify(game, player, "请从潮汐之门登岛。")
                end
            end
        end
    end
end

-- Keep the original layout indices to distinguish the two legacy turfs.
-- Record completion on the anchor so later manual repaving survives reloads.
local function updateFloor(game, anchor)
    if anchor._tlt_arena_floor then return end
    local terrain = game.inst.Map
    local under = game.inst.components and game.inst.components.undertile
    local legacy = { [5] = WORLD_TILES.CHECKER, [7] = WORLD_TILES.SCALE }
    for tz = -Map.HALF, Map.HALF do
        for tx = -Map.HALF, Map.HALF do
            local old = legacy[Map.Tile(tx, tz)]
            if old then
                local x, y = terrain:GetTileCoordsAtPoint(game.cx + tx * 4, 0, game.cz + tz * 4)
                if terrain:GetTile(x, y) == old and (not under or under:GetTileUnderneath(x, y) == nil) then
                    terrain:SetTile(x, y, WORLD_TILES.LAVAARENA_FLOOR)
                end
            end
        end
    end
    anchor._tlt_arena_floor = true
end

function V.Setup(game)
    if game._tlt_guard then return true end
    local anchor
    for _, ent in pairs(Ents) do
        if ent.prefab == "tlt_anchor" then anchor = ent
        elseif ent.prefab == "tlt_gate" then game.gate = ent
        elseif ent:HasTag("multiplayer_portal") then game.postern = ent end
    end
    if not anchor then return false, "未生成潮汐岛，请新建带海洋的默认地表世界。" end
    if not game.gate then
        local pt = game.postern and gateSite(game.postern)
        if not pt then return false, "绚丽之门附近找不到可放置潮汐之门的空地。" end
        game.gate = place("tlt_gate", pt.x, pt.z)
    end
    local x, _, z = anchor.Transform:GetWorldPosition()
    local cx, _, cz = game.inst.Map:GetTileCenterPoint(x - .1, 0, z - .1)
    game.cx, game.cz = cx, cz
    anchor.Transform:SetPosition(cx, 0, cz)
    updateFloor(game, anchor)
    decorate(game)
    game._tlt_guard = game.inst:DoPeriodicTask(.5, function() guard(game) end)
    return true
end

return V
