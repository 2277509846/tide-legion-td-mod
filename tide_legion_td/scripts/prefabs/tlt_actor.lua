-- Visual replicas only. There is no native combat, collision or loot here.
local assets = {}
local banks = [[rocky beefalo_basic beefalo_actions beefalo_build ds_pig_basic ds_pig_attacks
    pig_guard_build pigspotted_build merm_mummy_build merm_guard_build merm_lunar_build
    hound_basic hound_ocean hound_ice_ocean hound_red_ocean ds_spider_basic spider_build
    spider_warrior_build spider_wolf_build knight knight_build knight_nightmare bishop
    bishop_build bishop_nightmare bishop_attack walrus_basic walrus_attacks walrus_build
    manrabbit_basic manrabbit_attacks manrabbit_build lightning_goat_basic lightning_goat_actions
    lightning_goat_shocked_build slurtle ds_tallbird_basic pig_king deerclops_basic
    deerclops_actions deerclops_build bearger_basic bearger_actions bearger_build
    goosemoose_basic goosemoose_actions goosemoose_build dragonfly_basic dragonfly_actions
    dragonfly_fire_build progressbar_tiny tlt_elements slow_steam ice_splash elec_hit_fx lavaarena_hit_sparks_fx]]
for asset in string.gmatch(banks, "%S+") do
    assets[#assets+1] = Asset("ANIM","anim/"..asset..".zip")
end
local Meter = require("tlt_meter")

-- Bolt motion is cosmetic. Only the launch and relative end position replicate.
local function bolt(inst)
    if not ThePlayer or not ThePlayer:IsNear(inst, 54) then return end
    local x,_,z = inst.Transform:GetWorldPosition()
    local dx, dz = inst._dx:value()/10, inst._dz:value()/10
    local fx = CreateEntity()
    fx.entity:AddTransform()
    fx.entity:AddAnimState()
    fx:AddTag("FX")
    fx:AddTag("NOCLICK")
    fx.persists = false
    fx.AnimState:SetBank("bishop_attack")
    fx.AnimState:SetBuild("bishop_attack")
    fx.AnimState:PlayAnimation("shot_fx",true)
    fx.AnimState:SetLightOverride(1)
    if inst._mark:value()<=100 then fx.AnimState:SetMultColour(.28,.95,1,1)
    else fx.AnimState:SetMultColour(1,.32,.1,1) end
    fx.Transform:SetScale(.56,.56,.56)
    fx.Transform:SetPosition(x,1.25,z)
    local t = 0
    fx:DoPeriodicTask(FRAMES, function()
        t = t+1/7
        if t>=1 then fx:Remove() return end
        fx.Transform:SetPosition(x+dx*t,1.25+.55*math.sin(t*PI)-.45*t,z+dz*t)
    end)
    fx:DoTaskInTime(.5,fx.Remove)
end

local function actor(six)
    local inst = CreateEntity()
    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddDynamicShadow()
    inst.entity:AddNetwork()
    if six then inst.Transform:SetSixFaced() else inst.Transform:SetFourFaced() end
    inst.DynamicShadow:SetSize(1.1,.65)
    inst.AnimState:SetLightOverride(.48)
    inst:AddTag("NOCLICK")
    inst:AddTag("NOBLOCK")
    inst:AddTag("notarget")
    inst:AddTag("noattack")
    inst:AddTag("tlt_actor")
    inst.persists = false
    -- Rank/height and native symbol group + innate element are immutable.
    -- Health (1..100 blue, 101..200 orange) and attachment vary independently.
    inst._profile = net_byte(inst.GUID,"tlt.profile","tlt_markdirty")
    inst._style = net_byte(inst.GUID,"tlt.style","tlt_markdirty")
    inst._mark = net_byte(inst.GUID,"tlt.mark","tlt_markdirty")
    inst._aura = net_byte(inst.GUID,"tlt.aura","tlt_markdirty")
    inst._dx = net_shortint(inst.GUID,"tlt.dx")
    inst._dz = net_shortint(inst.GUID,"tlt.dz")
    inst._fire = net_event(inst.GUID,"tlt.fire")
    if not TheNet:IsDedicated() then
        inst:ListenForEvent("tlt_markdirty",Meter.Update)
        if not TheWorld.ismastersim then inst:ListenForEvent("tlt.fire",bolt) end
    end
    inst.entity:SetPristine()
    if not TheWorld.ismastersim then return inst end
    inst.SetProfile = function(self, rank, height, style)
        local quantized = math.min(31,math.max(1,math.floor(height*5+.5)))
        self._profile:set(quantized*8+rank)
        self._style:set(style or 0)
    end
    inst.Mark = function(self,n,aura)
        aura = aura or 0
        if self._mark:value()~=n or self._aura:value()~=aura then
            self._mark:set(n)
            self._aura:set(aura)
            if not TheNet:IsDedicated() then Meter.Update(self) end
        end
    end
    inst.Shoot = function(self,dx,dz)
        self._dx:set(math.floor(dx*10+.5))
        self._dz:set(math.floor(dz*10+.5))
        self._fire:push()
        if not TheNet:IsDedicated() then bolt(self) end
    end
    return inst
end

return Prefab("tlt_actor",function() return actor(false) end,assets),
       Prefab("tlt_actor_six",function() return actor(true) end,assets)
