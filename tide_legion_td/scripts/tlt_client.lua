-- Client-only ground overlays and input. Walking and camera control stay
-- with DST. Only the server opens stations or changes the board.
local Map = require("tlt_map")
local D = require("tlt_defs")
local T = require("tlt_locale")
local Art = require("tlt_art")
local Meter = require("tlt_meter")
local FX = require("tlt_effects")
local C = {}
local active, pending, dispatch
local stationNames = {T("招募兵营"), T("伐木场"), T("发兵营"), T("王座祭坛")}

local function localFx()
    local e = CreateEntity()
    e.entity:AddTransform()
    e.entity:AddAnimState()
    e.entity:SetCanSleep(false)
    e:AddTag("CLASSIFIED")
    e:AddTag("FX")
    e:AddTag("NOCLICK")
    e.persists = false
    return e
end

local function newCell(x,z)
    local e = localFx()
    local a = e.AnimState
    a:SetBank("gridplacer")
    a:SetBuild("gridplacer")
    a:PlayAnimation("anim")
    a:SetLightOverride(1)
    a:SetOrientation(ANIM_ORIENTATION.OnGround)
    a:SetLayer(LAYER_WORLD_BACKGROUND)
    a:SetSortOrder(5)
    e.Transform:SetScale(.58,.58,.58)
    e.Transform:SetPosition(x,0,z)
    return e
end

local function clearPreview(self)
    if self.preview and self.preview:IsValid() then self.preview:Remove() end
    self.preview = nil
end

local function clearGrid(self)
    clearPreview(self)
    for i,e in pairs(self.cells) do
        if e:IsValid() then e:Remove() end
        self.cells[i] = nil
    end
end

local function preview(self, id, level, x, z, can)
    local e = self.preview
    if not e or e.unit_id~=id or e.level~=level then
        clearPreview(self)
        e = localFx()
        e.unit_id, e.level = id, level
        local art = Art.Get("guard",id,nil,level)
        if art.six then e.Transform:SetSixFaced() else e.Transform:SetFourFaced() end
        e.Transform:SetRotation(90)
        local element = D.units[id].element
        Art.Apply(e.AnimState, art, element)
        Meter.Sigil(e, element)
        local scale = art.size * Art.LevelScale(level)
        e.AnimState:SetScale(scale,scale)
        e.AnimState:SetLightOverride(.65)
        self.preview = e
    end
    if can then e.AnimState:SetMultColour(.48,1,.65,.65)
    else e.AnimState:SetMultColour(1,.3,.22,.52) end
    e.Transform:SetPosition(x,0,z)
end

local function mouseInWorld(self)
    return self.owner==ThePlayer and self.owner.HUD
        and not self.owner.HUD:HasInputFocus() and not TheInput:GetHUDEntityUnderMouse()
        and not IsPaused()
end

local function station()
    local e = TheInput:GetWorldEntityUnderMouse()
    if not (e and e:HasTag("tlt_station")) then
        -- A visitor standing in front of a building must not obstruct it.
        e = nil
        for _,inst in ipairs(TheInput:GetAllEntitiesUnderMouse() or {}) do
            if inst:HasTag("tlt_station") then e=inst break end
        end
    end
    if e then
        local lane,kind
        for i=1,4 do
            if e:HasTag("tlt_lane_"..i) then lane=i end
            if e:HasTag("tlt_kind_"..i) then kind=i end
        end
        if lane and kind then return kind,lane,e end
    end
end

local function canEdit(self)
    local d = self.data
    if not d or d.phase~="build" or d.paused or not d.lane or d.lane.ready then return false end
    local x,_,z = self.owner.Transform:GetWorldPosition()
    return Map.InLane(d.me,x-d.cx,z-d.cz)
end

local function atPoint(d,x,z)
    if x and z then
        x,z = x-d.cx,z-d.cz
        local x0,z0 = Map.Cell(1,d.me,1)
        local col,row = math.floor((x-x0)/2.4+.5),math.floor((z-z0)/2.4+.5)
        if col>=0 and col<6 and row>=0 and row<5 then return 1+col+row*6 end
    end
end

local function hit(self)
    local d,h = self.data,self.hud
    local p = TheInput:GetWorldPosition()
    if not p then return end
    local i = atPoint(d,p.x,p.z)
    -- Outside placement mode, hit the torso as well as the feet. Project
    -- through the current camera so this works at every heading and zoom.
    if not h.move and not h.buy then
        local j = atPoint(d,TheInput:GetWorldXZWithHeight(.9))
        if j and d.lane.board[j] then return j end
    end
    return i
end

-- gridplacer draws only the four edges. Keep them legible against the
-- arena stone without covering the ground or the units inside the cell.
local colours = {
    empty = {.48,.92,1,.90}, full = {1,.63,.08,.96}, selected = {1,.95,.30,1},
    good = {.10,1,.30,1}, bad = {1,.10,.08,1}, hover = {1,1,1,1},
}

local function paintGrid(self, hover)
    local d,h = self.data,self.hud
    local board = d.lane.board
    local all = d.station==1 or h.move
    local moving = h.move and board[h.cell]
    local id = moving and moving.id or h.buy
    local can = hover and ((moving and hover~=h.cell)
        or (h.buy and not board[hover] and d.lane.gold>=D.units[h.buy].cost))
    for i=1,30 do
        local e = self.cells[i]
        if all or h.cell==i or (hover==i and board[i]) then
            if not e then
                local x,z = Map.Cell(1,d.me,i)
                e = newCell(d.cx+x,d.cz+z)
                self.cells[i] = e
            end
            local colour = h.cell==i and "selected" or board[i] and "full" or "empty"
            if hover==i then
                if id then colour=can and "good" or "bad"
                elseif i~=h.cell then colour="hover" end
            end
            if e.tint~=colour then
                e.tint=colour
                e.AnimState:SetMultColour(unpack(colours[colour]))
            end
        elseif e then
            e:Remove()
            self.cells[i]=nil
        end
    end
    if hover and id then
        local x,z = Map.Cell(1,d.me,hover)
        preview(self,id,moving and moving.level or 1,d.cx+x,d.cz+z,can)
    else
        clearPreview(self)
    end
end

local function showHint(self, text)
    local hint = self.hint
    if not text then
        if hint.shown then hint:Hide() end
        return
    end
    if not hint.shown then hint:Show() end
    if self.hintText~=text then
        self.hintText=text
        hint.label:SetSize(19)
        hint.label:SetAutoSizingString(text,T.en and 372 or 260)
    end
    local w,h = TheSim:GetScreenSize()
    local scale = math.min(w/1280,h/720)
    if scale>0 then
        local pos = TheInput:GetScreenPosition()
        local x,y = (pos.x-w/2)/scale,(pos.y-h/2)/scale
        local bound = T.en and 435 or 490
        hint:SetPosition(math.clamp(x,-bound,bound), y>275 and y-55 or y+48)
    end
end

local function update(self)
    local d,h = self.data,self.hud
    if not d then return end
    FX.Update(self.effects)
    local x,_,z = self.owner.Transform:GetWorldPosition()
    h.px = math.clamp(.5+(x-d.cx)/100,0,1)
    h.pz = math.clamp(.5-(z-d.cz)/132,0,1)
    local world = (d.phase=="build" or d.phase=="fight") and mouseInWorld(self)
    local hint,hover
    local edit = canEdit(self)
    if world then
        local kind,lane,building = station()
        if kind then
            local action = d.me~=lane and T("%d 路",lane) or d.phase~="build" and T("准备期开放")
                or d.lane.ready and T("先取消准备")
                or self.owner:GetDistanceSqToInst(building)>16 and T("靠近后右键") or T("右键打开")
            hint=stationNames[kind].."   ·   "..action
        elseif edit then
            hover = hit(self)
            local u = hover and d.lane.board[hover]
            if u and not h.move and not h.buy then
                local unit = D.units[u.id]
                hint=T("%s  ·  %s  ·  %d 级  ·  左键管理",unit.name,D.elements[unit.element].name,u.level)
            end
        end
    end
    showHint(self,hint)
    if edit then paintGrid(self,hover)
    elseif next(self.cells) or self.preview then clearGrid(self) end
end

local function click(self,left)
    local d,h = self.data,self.hud
    if not d or not mouseInWorld(self) then return false end
    if d.phase=="build" or d.phase=="fight" then
        if left then
            if canEdit(self) then
                local i = hit(self)
                if i and (h.move or h.buy or d.lane.board[i]) then
                    if d.station>1 then h:Cancel() end
                    h:Pick(i)
                end
            end
        else
            local kind,lane = station()
            if kind and not h.buy and not h.move then
                if lane~=d.me then h:Flash(T("请使用自己的建筑"))
                elseif d.phase~="build" then h:Flash(T("准备期开放"))
                elseif d.lane.ready then h:Flash(T("请先取消准备"))
                else dispatch("open",kind,lane) end
            else
                h:Cancel()
            end
        end
    end
    return true
end

-- FrontEnd converts the primary mouse button to ACCEPT before forwarding
-- it to PlayerHud. Consuming the entire pair here prevents click-to-walk
-- without disturbing WASD, chat, Escape, camera rotation or the mouse wheel.
local function bindInput(self)
    local root = self.owner.HUD
    -- A held mouse button or a predicted walk may predate the first
    -- island snapshot. End it once, leaving keyboard movement alone.
    local pc = self.owner.components.playercontroller
    local loco = self.owner.components.locomotor
    if loco and loco.bufferedaction and loco.bufferedaction.action==ACTIONS.WALKTO then
        loco:Clear()
        loco:Stop()
    end
    if pc and (pc.startdragtime or pc.draggingonground) then pc:OnLeftUp() end
    local original = root.OnControl
    local held = {}
    self.root,self.original = root,original
    self.control = function(screen, control, down, ...)
        if active==self then
            local left = control==CONTROL_ACCEPT and TheFrontEnd.isprimary
            if left or control==CONTROL_SECONDARY then
                if not down and held[control] then
                    held[control]=nil
                    return true
                elseif down and (held[control] or click(self,left)) then
                    held[control]=true
                    return true
                end
            end
        end
        return original(screen,control,down,...)
    end
    root.OnControl = self.control
end

local function clientProtection(self)
    if TheWorld.ismastersim then return end
    local c = self.owner.components
    local picker = c.playeractionpicker
    if picker and self.blocked~=picker then
        picker:PushBlockAllActionsFilter(self.owner,"tlt_visit_client")
        self.blocked=picker
    end
    local loco = c.locomotor
    if loco and self.loco~=loco then
        self.loco,self.hopping=loco,loco.allow_platform_hopping
        loco:SetAllowPlatformHopping(false)
    end
end

local function close(self)
    if active~=self then return end
    active=nil
    if self.root.OnControl==self.control then self.root.OnControl=self.original end
    if self.owner:IsValid() then
        local c = self.owner.components
        if self.blocked and c.playeractionpicker==self.blocked then
            self.blocked:PopBlockAllActionsFilter(self.owner,"tlt_visit_client")
        end
        if self.loco and c.locomotor==self.loco then self.loco:SetAllowPlatformHopping(self.hopping) end
    end
    clearGrid(self)
    FX.Update(self.effects,true)
    if self.hud.inst:IsValid() then self.hud:Kill() end
    for _, item in ipairs(self.hidden) do
        if item.inst:IsValid() then item:Show() end
    end
end

local function attach(controls)
    local self = {owner=controls.owner,cells={},effects={},hidden={},controls=controls}
    active=self
    for _,name in ipairs({"status","secondary_status","clock","bottomright_root","hover"}) do
        local w=controls[name]
        if w and w.shown then
            self.hidden[#self.hidden+1]=w
            w:Hide()
        end
    end
    local HUD = require("widgets/tlt_hud")
    self.hud = controls:AddChild(HUD(dispatch))
    local Widget = require("widgets/widget")
    local Text = require("widgets/text")
    local Image = require("widgets/image")
    local hint = self.hud:AddChild(Widget("TideStationHint"))
    local bg = hint:AddChild(Image("images/global.xml","square.tex"))
    bg:SetSize(T.en and 386 or 272,35)
    bg:SetTint(.038,.06,.074,.94)
    bg:SetClickable(false)
    hint.label = hint:AddChild(Text(BODYTEXTFONT,19))
    hint.label:SetClickable(false)
    hint.label:SetColour(1,.89,.65,1)
    hint:Hide()
    self.hint=hint
    self.hud.tick = function() update(self) end
    bindInput(self)
    return self
end

function C.Effects(batch)
    if active and active.data and active.data.phase=="fight" then
        FX.Push(active.effects, active.data.cx, active.data.cz, batch)
    end
end

function C.Update(data)
    pending=data
    local controls = ThePlayer and ThePlayer.HUD and ThePlayer.HUD.controls
    if active and (not data or active.owner~=ThePlayer or active.controls~=controls) then close(active) end
    if not (data and dispatch and controls) then return end
    local self = active or attach(controls)
    if self.data and (self.data.me~=data.me or self.data.epoch~=data.epoch) then clearGrid(self) end
    self.data=data
    clientProtection(self)
    self.hud:Apply(data)
    update(self)
end

function C.Install(env, send)
    if TheNet:IsDedicated() then return end
    dispatch=send
    env.AddClassPostConstruct("widgets/controls",function(controls)
        local owner = controls.owner
        local function cleanup()
            if active and active.controls==controls then C.Update(nil) end
        end
        controls.inst:ListenForEvent("playerdeactivated",cleanup,owner)
        controls.inst:ListenForEvent("onremove",cleanup,owner)
        controls.inst:DoTaskInTime(0,function()
            if pending and owner==ThePlayer then C.Update(pending) end
        end)
    end)
end

return C
