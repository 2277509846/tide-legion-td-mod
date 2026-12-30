-- Only the anchor and the gate persist. The server re-creates the scenery
-- from the arena geometry once per world load.
local function anchor()
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst:AddTag("NOCLICK")
    inst:AddTag("NOBLOCK")
    inst:AddTag("tlt_anchor")
    inst.OnSave = function(inst, data) data.arena_floor = inst._tlt_arena_floor end
    inst.OnLoad = function(inst, data) inst._tlt_arena_floor = data and data.arena_floor end
    return inst
end

local function lit(bank, animation, radius, r, g, b)
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddLight()
    inst.entity:AddNetwork()
    if bank == "winona_catapult" then inst.Transform:SetSixFaced() end
    inst.AnimState:SetBank(bank)
    inst.AnimState:SetBuild(bank)
    inst.AnimState:PlayAnimation(animation, true)
    inst.AnimState:SetLightOverride(.45)
    inst.Light:SetColour(r, g, b)
    inst.Light:SetRadius(radius)
    inst.Light:SetIntensity(.75)
    inst.Light:SetFalloff(.68)
    inst.Light:Enable(true)
    inst:AddTag("antlion_sinkhole_blocker")
    inst:AddTag("NOBLOCK")
    return inst
end

local function gate()
    local inst = lit("townportal", "idle_on_loop", 4, .3, .84, 1)
    inst.entity:AddMiniMapEntity()
    inst.MiniMapEntity:SetIcon("townportalactive.png")
    inst.MiniMapEntity:SetDrawOverFogOfWar(true)
    inst.MiniMapEntity:SetPriority(18)
    inst.AnimState:SetAddColour(0, .16, .28, 0)
    inst:AddTag("tlt_gate")
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end
    inst:AddComponent("inspectable")
    return inst
end

local function banner(cool)
    local r, g, b = cool and .48 or 1, cool and .87 or .58, cool and 1 or .34
    local inst = lit("pirate_flag_pole", "idle2", 19, r, g, b)
    inst.AnimState:OverrideSymbol("flag_01", "pirate_flag_pole", cool and "flag_02" or "flag_03")
    inst.AnimState:SetMultColour(r, g, b, 1)
    inst.AnimState:SetAddColour(r * .24, g * .24, b * .24, 0)
    inst:AddTag("NOCLICK")
    inst.persists = false
    inst.entity:SetPristine()
    return inst
end

local function rune(cool)
    local r, g, b = cool and .28 or 1, cool and .85 or .44, cool and 1 or .22
    local inst = lit("staff_purple_base_ground", "idle", 14, r, g, b)
    inst.AnimState:SetOrientation(ANIM_ORIENTATION.OnGround)
    inst.AnimState:SetLayer(LAYER_BACKGROUND)
    inst.AnimState:SetSortOrder(3)
    inst.AnimState:SetAddColour(r * .45, g * .45, b * .45, 0)
    inst.Transform:SetScale(.86, .86, .86)
    inst:AddTag("NOCLICK")
    inst.persists = false
    inst.entity:SetPristine()
    return inst
end

-- These use the art only. Vanilla crafting, targeting and combat components
-- would let the structures affect the survival world.
local stations = {
    { bank="merm_guard_tower", anim="idle" },
    { bank="carpentry_station", anim="idle" },
    { bank="winona_catapult", anim="idle_off" },
    { bank="crafting_table", anim="idle_full" },
}

local function station(kind)
    local spec = stations[kind]
    local assets = { Asset("ANIM", "anim/" .. spec.bank .. ".zip") }
    return Prefab("tlt_station_" .. kind, function()
        local inst = lit(spec.bank, spec.anim, 5, .45, .84, 1)
        MakeObstaclePhysics(inst, .75)
        inst.Transform:SetScale(.8, .8, .8)
        if kind == 3 then inst.AnimState:OverrideSymbol("wire", spec.bank, "dummy") end
        inst:AddTag("tlt_station")
        inst:AddTag("tlt_kind_" .. kind)
        inst.persists = false
        inst.entity:SetPristine()
        if TheWorld.ismastersim then inst:AddComponent("inspectable") end
        return inst
    end, assets)
end

local flagAssets = { Asset("ANIM", "anim/pirate_flag_pole.zip") }
local runeAssets = { Asset("ANIM", "anim/staff_purple_base_ground.zip") }
return Prefab("tlt_anchor", anchor, nil, {
        "tlt_gate", "tlt_blue_flag", "tlt_red_flag", "tlt_blue_rune", "tlt_red_rune",
        "tlt_station_1", "tlt_station_2", "tlt_station_3", "tlt_station_4",
    }),
    Prefab("tlt_gate", gate, {
        Asset("ANIM", "anim/townportal.zip"), Asset("MINIMAP_IMAGE", "townportalactive"),
    }),
    Prefab("tlt_blue_flag", function() return banner(true) end, flagAssets),
    Prefab("tlt_red_flag", function() return banner(false) end, flagAssets),
    Prefab("tlt_blue_rune", function() return rune(true) end, runeAssets),
    Prefab("tlt_red_rune", function() return rune(false) end, runeAssets),
    station(1), station(2), station(3), station(4)
