-- Local, short-lived DST animations and labels. Nothing here participates
-- in combat or requires a live target entity.
local D = require("tlt_defs")
local FX = {}
local visuals = {
    {"slow_steam", "steam1", .69},
    {"ice_splash", "melted", .44},
    {"ice_splash", "full", .5},
    {"lavaarena_hit_sparks_fx", "hit_1", .52, "hits_sparks"},
    {"elec_hit_fx", "sparks_1", .82},
    {"elec_hit_fx", "sparks_2", .77},
}

local function entity()
    local e = CreateEntity()
    e.entity:AddTransform()
    e.entity:SetCanSleep(false)
    e:AddTag("CLASSIFIED")
    e:AddTag("NOCLICK")
    e:AddTag("FX")
    e.persists = false
    return e
end

local function show(id,x,y,z,now)
    local v, reaction = visuals[id], D.reactions[id]
    local root = entity()
    root.entity:AddLabel()
    root.Transform:SetPosition(x,y,z)
    root.Label:SetFont(DEFAULTFONT)
    root.Label:SetFontSize(21)
    root.Label:SetUIOffset(0,30,0)
    root.Label:SetText(reaction.name)
    root.Label:SetColour(unpack(reaction.colour))
    root.Label:Enable(true)
    local particle = entity()
    root:AddChild(particle)
    particle.entity:AddAnimState()
    particle.Transform:SetPosition(0,1-y,0)
    particle.Transform:SetScale(v[3],v[3],v[3])
    local a = particle.AnimState
    a:SetBank(v[4] or v[1])
    a:SetBuild(v[1])
    a:SetLightOverride(1)
    local c = reaction.colour
    a:SetMultColour(c[1],c[2],c[3],1)
    a:PlayAnimation(v[2],false)
    particle:ListenForEvent("animover",particle.Remove)
    return {root=root,x=x,z=z,time=now}
end

function FX.Push(list, cx, cz, batch)
    local now = GetTime()
    for _,v in ipairs(batch) do
        if #list>=10 then break end
        local x,z = cx+v[2]/10,cz+v[3]/10
        local clear = true
        for _,old in ipairs(list) do
            if now-old.time<.25 and (old.x-x)^2+(old.z-z)^2<1 then clear=false break end
        end
        if clear and visuals[v[1]] then list[#list+1] = show(v[1],x,v[4]/10,z,now) end
    end
end

function FX.Update(list, clear)
    if #list==0 then return end
    local now = GetTime()
    for i=#list,1,-1 do
        local fx = list[i]
        local age = now-fx.time
        if clear or age>=.85 or not fx.root:IsValid() then
            if fx.root:IsValid() then fx.root:Remove() end
            table.remove(list,i)
        else
            fx.root.Label:SetUIOffset(0,30+math.floor(age*32),0)
        end
    end
end
return FX
