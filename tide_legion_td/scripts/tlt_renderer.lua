-- Presentation is rebuilt from the authoritative simulation. No prefabs or
-- GUIDs are stored in saves, and sleeping faces cannot affect battle logic.
local M = require("tlt_map")
local Art = require("tlt_art")
local D = require("tlt_defs")
local Renderer = {}

local function create(game, key, u, art, blue, element)
    local e = SpawnPrefab(art.six and "tlt_actor_six" or "tlt_actor")
    game.actors[key] = e
    e.art, e.level, e.blue, e.element = art, u.level, blue, element
    local a = e.AnimState
    -- Clients (including a listen host) apply symbol colours from _style.
    Art.Apply(a, art)
    e.pose = art.idle
    local factor = Art.LevelScale(u.level)
    -- Scale only the sprite. The attached health bar keeps its own size.
    a:SetScale(art.size * factor, art.size * factor)
    local rank = u.kind=="king" and 4 or (u.boss and 5 or
        (u.kind=="send" and 6 or (u.kind=="guard" and u.level or 0)))
    e:SetProfile(rank, art.height * factor, Art.Style(art, element))
    local shadow = u.kind=="king" and 4.4 or (u.boss and 2.6 or factor * 1.2)
    e.DynamicShadow:SetSize(shadow,shadow*.6)
    e.Transform:SetRotation(blue and 90 or -90)
    return e
end

local function draw(game, key, u, byid)
    local defends = u.kind=="king" or u.kind=="guard"
    local blue = (u.side==1)==defends
    local art, e = Art.Get(u.kind,u.id,u.boss,u.level,u.role),game.actors[key]
    local element = u.element
    if not element and u.kind=="guard" then element=D.units[u.id].element end
    if not element and u.kind=="send" then element=D.sends[u.id].element end
    if e and (not e:IsValid() or e.art~=art or e.level~=u.level or e.blue~=blue or e.element~=element) then
        if e:IsValid() then e:Remove() end
        e = nil
    end
    if not e then e = create(game,key,u,art,blue,element) end
    e.stamp = game.tick
    local x,z = game.cx+u.x,game.cz+u.z
    local moving = e.x and ((e.x-x)^2+(e.z-z)^2 > .0004)
    if not e.x or moving then
        if e.x and game.tick >= (e.striking or 0) then e:ForceFacePoint(x,0,z) end
        e.Transform:SetPosition(x,0,z)
        e.x,e.z = x,z
    end
    local hp = math.min(100,math.max(1,math.ceil(100*u.hp/u.maxhp)))
    e:Mark((blue and 0 or 100)+hp, u.aura)
    local chilled = (u.frozen or 0)>0 or (u.chill or 0)>0
    if e.chilled ~= chilled then
        e.chilled = chilled
        local a = e.AnimState
        if chilled then
            a:SetMultColour(.4,.8,1,1)
            a:SetAddColour(.08,.3,.55,0)
        else
            local c = art.tint
            if c then a:SetMultColour(c[1],c[2],c[3],1) else a:SetMultColour(1,1,1,1) end
            local glow = u.kind=="send" and .18 or .1
            if blue then a:SetAddColour(0,glow*.8,glow,0)
            else a:SetAddColour(glow,glow*.29,0,0) end
        end
    end
    local attack = u.attack or 0
    if attack>(e.lastattack or 0) then
        local t = byid and byid[u.target]
        -- A lethal hit removes the target from the live list in this step.
        -- Its actor remains available until the end of the display refresh.
        local prev = game.actors[u.target]
        if t or prev then
            local tx, tz = t and game.cx+t.x or prev.x, t and game.cz+t.z or prev.z
            if u.kind~="king" then e:ForceFacePoint(tx,0,tz) end
            local dx,dz=tx-x,tz-z
            -- A back-line creep still fires when a guard closes the gap.
            if u.role=="ranged" or (u.role~="melee" and dx*dx+dz*dz>6.25) then
                e:Shoot(dx,dz)
            end
        end
        e.AnimState:PlayAnimation(art.strike)
        e.AnimState:PushAnimation(art.idle,true)
        e.pose = art.idle
        e.striking = game.tick + 4
    elseif game.tick >= (e.striking or 0) then
        local pose = moving and art.walk or art.idle
        if e.pose~=pose then
            e.AnimState:PlayAnimation(pose,true)
            e.pose=pose
        end
    end
    e.lastattack=attack
end

-- A reaction can kill the victim before the next entity refresh. Send its
-- position while the previous actor's height is still available. The batch
-- is purely visual and scoped to the nearest four distinct targets.
function Renderer.Reactions(game, events)
    for _, link in pairs(game.online) do
        local px,_,pz = link.player.Transform:GetWorldPosition()
        px,pz = px-game.cx, pz-game.cz
        local batch, distances, seen = {}, {}, {}
        for _, event in ipairs(events) do
            local d = (event.x-px)^2 + (event.z-pz)^2
            if not seen[event.uid] and d < (distances[4] or 38*38) then
                seen[event.uid] = true
                local actor = game.actors[event.uid]
                local profile = actor and actor:IsValid() and actor._profile:value()
                local y = profile and math.floor(profile/8)*.31+.18 or 3
                local i = math.min(4,#batch+1)
                while i>1 and distances[i-1]>d do
                    batch[i],distances[i] = batch[i-1],distances[i-1]
                    i = i-1
                end
                batch[i] = {event.id,math.floor(event.x*10+.5),math.floor(event.z*10+.5),math.floor(y*10+.5)}
                distances[i] = d
            end
        end
        if #batch>0 then game.sendFx(link.player,link.ticket,game.epoch,batch) end
    end
end

function Renderer.Refresh(game)
    local s=game.state
    if s and s.phase=="fight" then
        local byid={}
        for _,u in ipairs(s.units) do byid[u.uid]=u end
        for _,u in ipairs(s.units) do
            if u.hp>0 then draw(game,u.uid,u,byid) end
        end
    elseif s then
        for side,team in ipairs(s.teams) do
            local x,z=M.King(side)
            if team.king.hp>0 then
                draw(game,-side,{kind="king",side=side,x=x,z=z,hp=team.king.hp,maxhp=team.king.maxhp})
            end
            if s.phase=="build" then
                for lane,l in ipairs(team.lanes) do
                    for i,g in ipairs(l.board) do
                        if g then
                            x,z=M.Cell(side,lane,i)
                            draw(game,-(side*1000+lane*100+i),
                                {kind="guard",side=side,x=x,z=z,id=g.id,level=g.level,hp=1,maxhp=1})
                        end
                    end
                end
            end
        end
    end
    for key,e in pairs(game.actors) do
        if e.stamp~=game.tick then
            if e:IsValid() then e:Remove() end
            game.actors[key]=nil
        end
    end
end
return Renderer
