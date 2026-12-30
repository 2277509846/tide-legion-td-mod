local D = require("tlt_defs")
local Art = require("tlt_art")
local Meter = {}

-- All overlays are local children. They follow the actor and disappear with
-- it, including on network removal, preview cancellation or a round change.
local function child(parent)
    local e = CreateEntity()
    e.entity:AddTransform()
    e.entity:AddAnimState()
    e.Transform:SetNoFaced()
    e:AddTag("CLASSIFIED")
    e:AddTag("FX")
    e:AddTag("NOCLICK")
    e:AddTag("NOBLOCK")
    e.persists = false
    parent:AddChild(e)
    e.AnimState:SetLightOverride(1)
    return e
end

local function icon(parent)
    local e = child(parent)
    e.AnimState:SetBank("tlt_elements")
    e.AnimState:SetBuild("tlt_elements")
    return e
end

-- The ground mark is innate, independent of any temporary attachment.
function Meter.Sigil(inst, element, boss)
    local e = icon(inst)
    e.isSigil = true
    inst.sigil = e
    -- Offset from the centre of the actor's shadow; keep a normal mark
    -- inside its placement cell. The grid underneath uses sort order 5.
    e.Transform:SetPosition(0, 0, boss and 1.05 or .55)
    local a = e.AnimState
    a:SetOrientation(ANIM_ORIENTATION.OnGround)
    a:SetLayer(LAYER_WORLD_BACKGROUND)
    a:SetSortOrder(6)
    local scale = boss and 2.55 or 1.75
    a:SetScale(scale, scale)
    a:SetMultColour(1, 1, 1, .78)
    a:PlayAnimation(D.elements[element].icon, true)
end

-- One local billboard per visible actor. The stock progress animation already
-- contains the frame, background and fill. No UI projection or update task.
local badges = { "★", "★★", "★★★", "◆", "◆◆", "◇" }
function Meter.Create(inst, profile, blue)
    local rank = profile % 8
    local height = math.floor(profile / 8) / 5
    local royal, boss = rank == 4, rank == 5
    local meter = child(inst)
    meter.Transform:SetPosition(0, height * 1.55 + .18, 0)
    local a = meter.AnimState
    a:SetBank("progressbar_tiny")
    a:SetBuild("progressbar_tiny")
    a:PlayAnimation("fill_progress")
    a:SetFinalOffset(6)
    a:SetScale(royal and 6 or (boss and 4.1 or 2.2), (royal or boss) and 3.6 or 2.4)
    a:SetSymbolMultColour("base", .12, .14, .18, 1)
    a:SetSymbolMultColour("texture", 1, 1, 1, .35)
    a:SetSymbolMultColour("fill", .18, .18, .18, 1)
    if blue then a:SetSymbolAddColour("fill", .04, .85, .76, 0)
    else a:SetSymbolAddColour("fill", .93, .23, .09, 0) end
    if rank ~= 0 then
        meter.entity:AddLabel()
        local label = meter.Label
        label:SetFont(DEFAULTFONT)
        label:SetFontSize((royal or boss) and 19 or 14)
        label:SetUIOffset(0, (royal or boss) and 13 or 10, 0)
        label:SetText(badges[rank])
        if rank == 6 then label:SetColour(1, .93, .77)
        else label:SetColour(1, .83, .39) end
        label:Enable(true)
    end
    return meter
end

local function attachment(meter, rank, id)
    if (meter.aura or 0) == id then return end
    meter.aura = id
    local element = D.elements[id]
    if not element then
        if meter.badge then meter.badge:Hide() end
        return
    end
    if not meter.badge then
        meter.badge = icon(meter)
        meter.badge.Transform:SetPosition(0, 0, 0)
        meter.badge.AnimState:SetFinalOffset(7)
    else
        meter.badge:Show()
    end
    -- The offset is authored in billboard space so it stays to the right
    -- of the bar even when the player rotates the camera.
    local prefix = rank == 5 and "boss_" or "aura_"
    meter.badge.AnimState:PlayAnimation(prefix .. element.icon, true)
end

function Meter.Update(inst)
    local n, profile = inst._mark:value(), inst._profile:value()
    if n == 0 or profile == 0 then return end
    -- Style is immutable for the lifetime of an actor. It can arrive after
    -- the health update on remote replicas.
    local style = inst._style:value()
    if style ~= 0 and not inst.sigil then
        local element = Art.Accent(inst.AnimState, style)
        if element then Meter.Sigil(inst, element, profile % 8 == 5) end
    end
    if not inst.meter then inst.meter = Meter.Create(inst, profile, n <= 100) end
    inst.meter.AnimState:SetPercent("fill_progress", ((n - 1) % 100 + 1) / 100)
    attachment(inst.meter, profile % 8, inst._aura:value())
end
return Meter
