"""Exercise the HUD against installed DST widgets. Run with en (default) or zh."""
from pathlib import Path
from zipfile import ZipFile
from functools import lru_cache
import os
import struct
import sys

root = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(root / ".test_tools"))
from lupa.lua51 import LuaRuntime

game = Path(os.environ.get("DST_GAME", r"D:\Games\Steam\steamapps\common\Don't Starve Together"))
language = sys.argv[1] if len(sys.argv) > 1 else "en"
if language not in ("en", "zh"):
    raise SystemExit("Usage: python tests/ui.py [en|zh]")
lua = LuaRuntime(unpack_returned_tuples=True)
lua.globals().language = language
lua.globals().package.path = (root / "tide_legion_td/scripts/?.lua").as_posix()
with ZipFile(game / "data/databundles/scripts.zip") as archive:
    for mod in ("class", "vector3", "widgets/widget", "widgets/text", "widgets/image",
                "widgets/uianim", "widgets/button", "widgets/imagebutton", "cameras/followcamera"):
        lua.globals().package.preload[mod] = lua.compile(archive.read("scripts/" + mod + ".lua").decode("utf-8-sig"), name=mod)

# Native UIAnim exposes the current down-facing frame. Read it from the
# installed game's own bank before checking the HUD transform.
@lru_cache(None)
def animations(bank):
    archive = {
        "pigman": "ds_pig_basic", "spider": "ds_spider_basic", "tallbird": "ds_tallbird_basic",
        "bishop": "bishop", "knight": "knight", "slurtle": "slurtle", "Pig_King": "pig_king",
        "rocky": "rocky",
    }.get(bank, bank + "_basic")
    path = game / "data/anim" / (archive + ".zip")
    if bank == "tlt_elements":
        path = root / "tide_legion_td/anim/tlt_elements.zip"
    with ZipFile(path) as data:
        raw = data.read("anim.bin")
    assert raw[:8] == b"ANIM\x04\0\0\0"
    bounds = {}
    pos = 24
    for _ in range(struct.unpack_from("<I", raw, 20)[0]):
        length, = struct.unpack_from("<I", raw, pos)
        name = raw[pos + 4:pos + 4 + length].decode()
        pos += 4 + length
        facing, _, _, frames = struct.unpack_from("<BIfI", raw, pos)
        pos += 13
        if facing & (1 << 3):
            x, y, w, h = struct.unpack_from("<ffff", raw, pos)
            bounds[name] = (x - w/2, y - h/2, x + w/2, y + h/2)
        for _ in range(frames):
            events, = struct.unpack_from("<I", raw, pos + 16)
            pos += 20 + events * 4
            elements, = struct.unpack_from("<I", raw, pos)
            pos += 4 + elements * 40
    assert pos <= len(raw), bank
    return bounds


def frame_bounds(bank, animation):
    return animations(bank)[animation]


icons = animations("tlt_elements")
assert len(icons) == 12
for name in ("water", "fire", "ice", "thunder"):
    for prefix, x in (("", 0), ("aura_", 141), ("boss_", 228)):
        left, top, right, bottom = icons[prefix + name]
        assert abs((left + right) / 2 - x) < 3 and abs(top + bottom) < 6
        assert 48 < right - left <= 96 and 60 < bottom - top <= 96
        if prefix:
            assert left > (187 if prefix == "boss_" else 101)


lua.globals().frame_bounds = frame_bounds
lua.execute(r"""
local noop = function() end
local T = require("tlt_locale")
T.Configure(language)
local function tr(en, zh)
    return language=="en" and en or zh
end
assert(T.en == (language=="en"))
require("class"); require("vector3")
ValidateLineNumber, GetGameModeProperty = noop, noop
STRINGS = {UI={HELP={SELECT="Select"}}}
resolvefilepath = function(name) return name end
ANIM_ORIENTATION = {OnGround=4}
CONTROL_ACCEPT, CONTROL_SECONDARY = 1000, 1001
FACING_DOWN = 3
function GetInventoryItemAtlas(tex) return "inventoryimages.xml" end
function IsPaused() return false end
function math.clamp(v, a, b) return math.min(b, math.max(a, v)) end
local now = 0
local width, height = 1280, 720
TheSim={GetScreenSize=function() return width,height end}
DEGREES=math.pi/180
function GetTime() return now end
function lerp(a,b,t) return a+(b-a)*t end
package.preload.camerashake = noop
local Camera = require("cameras/followcamera")
Camera.Apply = noop
TheCamera = Camera()
local function native()
    return setmetatable({
        SetSize = function(o,w,h) o.size={w,h} end,
        GetSize = function(o) return unpack(rawget(o,"size") or {32,32}) end,
        SetScale = function(o,x,y,z) o.scale={x,y,z} end,
        GetScale = function(o) return unpack(rawget(o,"scale") or {1,1,1}) end,
        SetPosition = function(o,x,y,z) o.pos={x,y,z} end,
        GetLocalPosition = function(o) return unpack(rawget(o,"pos") or {0,0,0}) end,
        SetString = function(o,s) o.value=s end,
        SetText = function(o,s) o.label=s end,
        Enable = function(o,s) o.enabled=s end,
        GetString = function(o) return rawget(o,"value") end,
        GetWorldPosition = function(o) return unpack(rawget(o,"pos") or {0,0,0}) end,
        SetMultColour = function(o,r,g,b,a) o.tint={r,g,b,a} end,
        accents={},
        SetSymbolAddColour = function(o,name,r,g,b,a) o.accents[name]={r,g,b,a} end,
        SetBank = function(o,name) o.bank=name end,
        SetBuild = function(o,name) o.build=name end,
        PlayAnimation = function(o,name,loop) o.animation,o.loop=name,loop end,
        PushAnimation = function(o,name,loop) o.queued,o.queuedLoop=name,loop end,
        SetPercent = function(o,name,value) o.percent=value end,
        GetVisualBB = function(o) return frame_bounds(o.bank,o.animation) end,
        SetLightOverride = function(o,v) o.light=v end,
        GetRegionSize = function() return 50, 20 end,
    }, {__index=function() return noop end})
end
local cells = {}
function CreateEntity()
    local obj = {
        entity=native(), TextWidget=native(), ImageWidget=native(), UITransform=native(),
        Transform=native(), AnimState=native(), DynamicShadow=native(), Label=native(), components={uianim=native()},
        AddComponent=noop, DoStaticTaskInTime=noop, ListenForEvent=noop,
        attached={},
        AddChild=function(o,child) o.child=child; o.attached[child]=true end, ForceFacePoint=noop,
        Hide=function(o) o.hidden=true end, Show=function(o) o.hidden=false end,
        AddTag=function(o,t) if t=="FX" then cells[o]=true end end,
        IsValid=function(o) return not o.gone end,
        Remove=function(o) o.gone=true; cells[o]=nil; for child in pairs(o.attached) do child:Remove() end end,
    }
    return obj
end
TheFrontEnd=native()
TheNet={IsDedicated=function() return false end}
local M = require("tlt_map")
local D = require("tlt_defs")
local plan = require("tlt_waves").Generate(17)
local point, over, hover, focus, blocked, walkInputs = nil,nil,nil,false,0,0
TheWorld={ismastersim=false}
TheInput={
    GetWorldPosition=function() return point end,
    GetWorldXZWithHeight=function() if point then return point.x,point.z end end,
    GetWorldEntityUnderMouse=function() return hover end,
    GetAllEntitiesUnderMouse=function() return hover and {hover} or {} end,
    GetScreenPosition=function() return Vector3(width/2,height/2,0) end,
    GetHUDEntityUnderMouse=function() return over end,
}
local Widget=require("widgets/widget")
local controls=Widget("controls")
local function normalInput() walkInputs=walkInputs+1 return false end
local loco={allow_platform_hopping=true,SetAllowPlatformHopping=function(o,b) o.allow_platform_hopping=b end}
ACTIONS={WALKTO={}}
loco.bufferedaction={action=ACTIONS.WALKTO}
function loco:Clear() self.bufferedaction=nil end
function loco:Stop() self.stopped=true end
local pc={draggingonground=true,startdragtime=.5}
function pc:OnLeftUp() self.draggingonground=false self.startdragtime=nil end
ThePlayer=CreateEntity()
ThePlayer.components={
    playercontroller=pc,
    locomotor=loco,
    playeractionpicker={PushBlockAllActionsFilter=function() blocked=blocked+1 end,
        PopBlockAllActionsFilter=function() blocked=blocked-1 end},
}
ThePlayer.GetDistanceSqToInst=function() return 3 end
ThePlayer.HUD={HasInputFocus=function() return focus end, controls=controls, OnControl=normalInput}
controls.owner=ThePlayer
controls.status=controls:AddChild(Widget("status"))
controls.hover=controls:AddChild(Widget("survival_hover"))
local sent={}
local C=require("tlt_client")
local function push(d)
    local snapshot={}
    for k,v in pairs(d) do snapshot[k]=v end
    T.View(snapshot)
    C.Update(snapshot)
end
C.Install({AddClassPostConstruct=function(_,fn) fn(controls) end},
    function(...) sent[#sent+1]={...} end)
local d={n=1, me=1, viewlane=0, viewside=1, cx=100, cz=200, people={{name="守军",ready=false}},
    phase="lobby",wave=1,time=60,admin=true,kings={},loads={0},station=0,inlane=false,epoch=1}
push(d)
local h
for w in pairs(controls.children) do if w.name=="TideLegion" then h=w end end
assert(h and h.modal.shown and not controls.status.shown)
assert(not h.ad, "public build must not create an ad")
assert(h.title:GetString()==tr("Tide Legion","潮 汐 军 团"))
assert(not h.buffs:IsVisible() and not h.standings:IsVisible())
assert(not pc.draggingonground and not pc.startdragtime and loco.stopped and not loco.bufferedaction)
assert(blocked==1 and not loco.allow_platform_hopping)
h.primary.onclick()
assert(sent[1][1]=="ready")
d.phase,d.viewlane,d.inlane,d.epoch="build",1,true,2
d.waveElements,d.nextElements=plan[1].preview,plan[2].preview
local l={board={},hand={1,2,3,4,5,6},gold=500,wood=100,income=40,workers=1,tech=0,rerollsUsed=0,
    incoming={},kills=0,leaks=0,sent=0,support=0}
d.lane=l
for i=1,30 do l.board[i]=false end
for i=1,2 do d.kings[i]={hp=1200,maxhp=1200,levels={0,0,0},leaks=0} end
local function walk(k)
    local x,z=M.Station(1,k)
    ThePlayer.Transform:SetPosition(x+d.cx+1.8,0,z+d.cz)
end
walk(1)
push(d)
assert(not h.stations[1].shown and not next(cells))
local function click(left)
    local key=left and CONTROL_ACCEPT or CONTROL_SECONDARY
    TheFrontEnd.isprimary=left
    local a=ThePlayer.HUD:OnControl(key,true)
    local b=ThePlayer.HUD:OnControl(key,false)
    TheFrontEnd.isprimary=false
    return a and b
end
local function openStation(k)
    walk(k)
    hover={HasTag=function(_,t) return t=="tlt_station" or t=="tlt_lane_1" or t=="tlt_kind_"..k end}
    h:OnUpdate()
    assert(click(false))
    local cmd=sent[#sent]
    assert(cmd[1]=="open" and cmd[2]==k and cmd[3]==1)
    hover=nil
    d.station=k
    push(d)
    assert(h.stations[k].shown)
end
local function aim(i)
    local x,z=M.Cell(1,1,i)
    point=Vector3(x+d.cx,0,z+d.cz)
    h:OnUpdate()
end
local function countCells()
    local count,preview=0
    for e in pairs(cells) do
        if e.unit_id then preview=e elseif not e.isSigil then count=count+1 end
    end
    return count,preview
end
local function last(op,a,b)
    local cmd=sent[#sent]
    assert(cmd[1]==op and (not a or cmd[2]==a) and (not b or cmd[3]==b),
        tostring(cmd[1]).." was sent instead of "..op)
end
local function checkIcon(icon,id)
    local a=icon:GetAnimState()
    assert(icon:IsVisible() and icon.element==id and a.bank=="tlt_elements" and a.build==a.bank)
    assert(a.animation==D.elements[id].icon and a.loop)
end
local function verifyPortrait(card, preview)
    local frame, model = card.frame, card.model
    local w,h = frame:GetSize()
    local fp,mp = frame:GetPosition(),model:GetPosition()
    local size=type(preview)=="number" and preview or preview and 49 or 64
    assert(w==h and w==size and fp.x==mp.x and fp.y==mp.y)
    local anim=model.anim
    local state=anim:GetAnimState()
    assert(state.loop and state.bank==model.art.bank and state.build==model.art.build and state.animation==model.art.idle)
    local left,top,right,bottom=state:GetVisualBB()
    assert(string.sub(state.bank,1,4)~="tlt_" and right>left and bottom>top)
    local sx,sy=anim:GetLooseScale()
    local pos=anim:GetPosition()
    -- Build space Y increases down the sprite; positive HUD Y moves up.
    assert(sx>0 and sx==sy and math.abs(pos.x+(left+right)*sx/2)<.001,"portrait X")
    assert(math.abs(pos.y-(top+bottom)*sy/2)<.001,"portrait Y")
    local drawn=math.max((right-left)*sx,(bottom-top)*sy)
    assert(drawn<=w-6 and drawn>=w*.8,"portrait scale")
    if preview then return end
    checkIcon(card.elementIcon,card.element)
    assert(next(state.accents) and model.element==card.element)
    assert(mp.x==0 and mp.y==0)
    local label=card.price or card.level
    assert(label:GetPosition().y+11 < -h/2,"footer overlaps unit")
    if card.income then assert(card.income:GetPosition().y+20<label:GetPosition().y) end
    local fw,fh=card.footer:GetSize()
    local base=card:GetPosition().y+card.parent:GetPosition().y
    assert(fw==w and base+card.footer:GetPosition().y-fh/2>=-350,"footer clipped")
    assert(base+h/2 < -182,"hover panel overlaps icon")
end
local screens={{1280,720},{1920,1080},{1024,768},{1440,900}}
local function verifyActors()
    local Art=require("tlt_art")
    local Renderer=require("tlt_renderer")
    local builds={
        guard={"rocky","beefalo_build","pig_guard_build","hound_ocean","spider_warrior_build",
            "knight_nightmare","walrus_build","bishop_build","bishop_nightmare","spider_wolf_build",
            "pigspotted_build","lightning_goat_shocked_build"},
        send={"merm_mummy_build","slurtle","ds_tallbird_basic","merm_lunar_build","hound_red_ocean","knight_nightmare"},
    }
    assert(Art.Get("king").bank=="Pig_King")
    for id,build in pairs({[13]="bishop_build",[16]="walrus_build",[19]="bishop_nightmare"}) do
        assert(Art.Get("creep",id).build==build)
    end
    -- Drive the normal prefab and meter code as a local host. Only engine
    -- netvars, entity components and the prefab registry need replacement.
    TheWorld.ismastersim=true
    Asset=noop
    local spawns={}
    Prefab=function(name,fn) spawns[name]=fn return fn end
    require("prefabs/tlt_actor")
    SpawnPrefab=function(name)
        local e=spawns[name]()
        e.prefab=name
        return e
    end
    net_byte=function()
        local n=0
        return {set=function(_,v) assert(v>=0 and v<=255); n=v end, value=function() return n end}
    end
    net_shortint,net_event=noop,noop
    local u={uid=1,side=1,hp=40,maxhp=80,x=0,z=0}
    local game={actors={},cx=0,cz=0,tick=0,state={phase="fight",units={u}}}
    local function advance()
        game.tick=game.tick+1
        Renderer.Refresh(game)
        return game.actors[1]
    end
    for _,kind in ipairs({"guard","send"}) do
        local guard=kind=="guard"
        for id=1,guard and 12 or 6 do
            local m=Art.Get(kind,id)
            assert(m.build==builds[kind][id],m.build)
            for level=1,guard and 3 or 1 do
                u.kind,u.id,u.level,u.attack=kind,id,level,0
                u.element=(guard and D.units or D.sends)[id].element
                local old=game.actors[1]
                local e=advance()
                assert(not old or not old:IsValid())
                local a=e.AnimState
                assert(e.prefab==((guard and id==2) and "tlt_actor_six" or "tlt_actor"))
                assert(e.art==m and a.bank==m.bank and a.build==m.build)
                assert(e._style:value()==Art.Style(m,u.element) and next(a.accents))
                assert(e.sigil.isSigil and e.sigil.AnimState.animation==D.elements[u.element].icon)
                assert(not e.meter.badge,"innate element is not a temporary aura")
                assert(a.animation==m.idle and a.loop)
                local factor=1+.085*(level-1)
                assert(a.scale[1]==m.size*factor and a.scale[1]==a.scale[2])
                local height=math.floor(m.height*factor*5+.5)
                assert(e._profile:value()==8*height+(guard and level or 6))
                local _,y=e.meter.Transform:GetWorldPosition()
                assert(y==height/5*1.55+.18 and e.meter.AnimState.percent==.5)
                assert(e._mark:value()==(guard and 50 or 150))
                u.x=u.x+.2
                assert(advance()==e and a.animation==m.walk and a.loop)
                u.attack=1
                assert(advance()==e and a.animation==m.strike and a.queued==m.idle and a.queuedLoop)
            end
        end
    end
    u.aura,u.frozen=1,10
    local e=advance()
    local badge=e.meter.badge
    assert(badge.AnimState.animation=="aura_water" and not badge.hidden and e.chilled)
    assert(e._aura:value()==1 and e.AnimState.tint[1]==.4)
    u.aura,u.frozen=nil,0
    assert(advance()==e and badge.hidden and not e.chilled and not e.sigil.hidden)
    assert(e.AnimState.tint[1]==e.art.tint[1] and e._aura:value()==0)
    u.aura=4
    assert(advance().meter.badge==badge and badge.AnimState.animation=="aura_thunder" and not badge.hidden)
    u.kind,u.id,u.boss,u.element,u.aura="creep",20,true,3,2
    local boss=advance()
    assert(boss.sigil.AnimState.animation=="ice" and boss.meter.badge.AnimState.animation=="boss_fire")
    assert(not badge:IsValid() and not e.sigil:IsValid())
    u.kind,u.boss,u.element,u.aura="king",nil,nil,nil
    local king=advance()
    assert(king._style:value()==0 and not king.sigil and not king.meter.badge)
    local bursts=0
    game.online={{player=ThePlayer,ticket=44}}
    game.epoch=11
    game.sendFx=function(player,ticket,epoch,batch)
        assert(player==ThePlayer and ticket==44 and epoch==11)
        assert(#batch==4 and batch[1][1]==6 and batch[4][1]==3)
        bursts=bursts+1
    end
    local events={}
    for i=1,6 do events[i]={uid=i,id=i,x=6-i,z=1} end
    events[7]=events[6]
    Renderer.Reactions(game,events)
    assert(bursts==0,"out of range")
    local x,y,z=ThePlayer.Transform:GetWorldPosition()
    ThePlayer.Transform:SetPosition(0,0,0)
    Renderer.Reactions(game,events)
    assert(bursts==1,"nearest targets")
    ThePlayer.Transform:SetPosition(x,y,z)
    u.hp=0
    assert(not advance() and not next(cells))
    TheWorld.ismastersim=false
    Asset,Prefab,SpawnPrefab,net_byte,net_shortint,net_event=nil,nil,nil,nil,nil,nil
end
local function buffTip(menu, icon, id)
    local name, effect = T.Buff(id)
    assert(icon:IsVisible() and icon.id==id and icon.item:IsVisible())
    assert(icon.item.texture==require("tlt_buffs").defs[id].icon..".tex")
    icon.ongainfocusfn()
    assert(menu.tip:IsVisible() and not menu.tip.combo:IsVisible())
    local kind=id<=6 and tr("Offense","进攻") or tr("Defense","防守")
    assert(menu.tip.lines[1]:GetString()==kind.."  ·  "..name)
    assert(menu.tip.lines[2]:GetString()==effect)
    local scope=id<=6 and tr("boss","首领") or tr("throne","王座")
    assert(string.find(menu.tip.lines[3]:GetString(),scope,1,true))
end

local function verifyBuffs(menu)
    local sent,bar={},menu.buffs
    local original=menu.send
    menu.send=function(...) sent[#sent+1]={...} end
    local function update(options,pick,ready,phase,me,wave,paused)
        local data,lane={},{}
        for k,v in pairs(d) do data[k]=v end
        for k,v in pairs(l) do lane[k]=v end
        lane.buffOptions,lane.buff,lane.ready=options,pick,ready
        data.me,data.phase,data.paused=me or 1,phase or "build",paused
        data.lane=data.me>0 and lane or nil
        data.station,data.wave=1,wave or 1
        menu:Apply(data)
    end
    update()
    assert(not bar:IsVisible(),"legacy wave must have no picker")
    for _,offer in ipairs({{1,7,2},{8,3,9},{4,10,5},{11,6,12}}) do
        update(offer)
        assert(bar:IsVisible() and not bar.current:IsVisible() and #bar.options==3)
        for i,b in ipairs(bar.options) do
            buffTip(menu,b,offer[i])
            assert(b.sword.shown==(b.id<=6) and b.helm.shown==(b.id>6))
            local x=bar:GetPosition().x+b:GetPosition().x
            assert(x-28>=-640 and x+28<menu.tip:GetPosition().x-187)
            assert(bar:GetPosition().y+28<menu.wallet:GetPosition().y-34)
            b.onlosefocusfn()
        end
    end
    local offer={11,6,12}
    menu.cards[1].onclick()
    local bought=menu.buy
    assert(bought and menu.stations[1]:IsVisible())
    menu.ready.ongainfocusfn()
    assert(string.find(menu.tip.lines[4]:GetString(),tr("defense","防守"),1,true))
    menu.ready.onlosefocusfn()
    bar.options[2].onclick()
    assert(#sent==1 and sent[1][1]=="buff" and sent[1][2]==2 and sent[1][3]==1)
    update(offer,6)
    assert(not bar.options[2]:IsVisible() and bar.current.check:IsVisible())
    buffTip(menu,bar.current,6)
    bar.current.onclick()
    assert(not bar.current:IsVisible() and not menu.tip.shown)
    update(offer,6)
    assert(bar.options[2].check:IsVisible() and not bar.options[1].check:IsVisible())
    bar.options[2].onclick()
    assert(#sent==1 and bar.current:IsVisible())
    bar.current.onclick()
    bar.options[1].onclick()
    assert(#sent==2 and sent[2][2]==1 and sent[2][3]==1)
    update(offer,11)
    assert(menu.buy==bought and menu.stations[1]:IsVisible())
    buffTip(menu,bar.current,11)
    menu.ready.onclick()
    assert(sent[3][1]=="ready")
    update(offer,11,true)
    buffTip(menu,bar.current,11)
    assert(menu.tip.lines[4]:GetString()==tr("Locked for this wave","本波增益已锁定"))
    bar.current.onclick()
    assert(not bar.editable and not bar.options[1]:IsVisible())
    update(offer,11,false)
    bar.current.onclick()
    assert(bar.options[1]:IsVisible())
    update(offer,11,false,"build",1,1,true)
    assert(not bar.editable and not bar.options[1]:IsVisible())
    update(nil,11,false,"fight")
    buffTip(menu,bar.current,11)
    bar.current.onclick()
    assert(not bar.options[1]:IsVisible() and #sent==3)
    update(nil,nil,false,"fight",0)
    assert(not bar:IsVisible() and not menu.tip.shown)
    update(nil,nil,false,"fight",1)
    assert(not bar:IsVisible(),"legacy battle")
    update(offer,nil,false,"build",1,2)
    bar.options[3].onclick()
    assert(sent[4][1]=="buff" and sent[4][2]==3 and sent[4][3]==2)
    menu.send=original
end

local function verifyStandings(menu)
    local board=menu.standings
    assert(not board:IsVisible())
    local data={}
    for k,v in pairs(d) do data[k]=v end
    data.standings,data.n,data.station,data.people={},4,0,{}
    for side=1,2 do
        local lanes={}
        for i=1,4 do
            local ai=side==2 or i>2
            lanes[i]={name="潮汐军团测试昵称 "..side.."-"..i,ai=ai,bot=ai or i==2,
                workers=i,tech=i-1,income=101+i,woodIncome=D.Wood(i,i-1)}
        end
        data.standings[side]={lanes=lanes}
    end
    data.people=data.standings[1].lanes
    menu:Apply(data)
    assert(board:IsVisible() and not board.folded and board.body.shown and not board.summary.shown)
    assert(not board.headers.remaining:IsVisible())
    for side,rows in ipairs(board.rows) do
        for i,row in ipairs(rows) do
            local p=data.standings[side].lanes[i]
            assert(row:IsVisible() and row.mine.shown==(side==1 and i==1) and row.bot.shown==p.bot)
            assert(not row.buff:IsVisible(),"picks are private during deployment")
            for _,key in ipairs({"workers","tech","income","woodIncome"}) do
                assert(row[key]:GetString()==tostring(p[key]))
            end
            row.ongainfocusfn()
            assert(menu.tip.lines[1]:GetString()==p.name)
            row.onlosefocusfn()
            p.remaining=(i-1)*side
            p.buff=(side-1)*6+i
        end
        data.standings[side].remaining=6*side
    end
    board.toggle.onclick()
    data.phase="fight"
    menu:Apply(data)
    assert(board.folded and not board.body.shown and board.summary:IsVisible())
    assert(board.totals[1]:GetString()=="6" and board.totals[2]:GetString()=="12")
    board.toggle.onclick()
    for side,rows in ipairs(board.rows) do
        for i,row in ipairs(rows) do
            assert(row.remaining:IsVisible() and row.remaining:GetString()==tostring((i-1)*side))
            buffTip(menu,row.buff,data.standings[side].lanes[i].buff)
            assert(row.nameLabel:GetPosition().x+row.nameWidth/2<row.buff:GetPosition().x-11)
            assert(row.buff:GetPosition().x+11<row.workers:GetPosition().x-11)
            row.buff.onlosefocusfn()
        end
    end
    local mine=data.lane
    data.me,data.lane=0,nil
    menu:Apply(data)
    buffTip(menu,board.rows[2][4].buff,10)
    assert(not menu.buffs:IsVisible(),"spectators only see the public board")
    data.me,data.lane=1,mine
    data.standings[2].lanes[4].buff=nil
    menu:Apply(data)
    assert(not board.rows[2][4].buff:IsVisible() and not menu.tip.shown)
    board.headers.remaining.ongainfocusfn()
    assert(menu.tip.lines[1]:GetString()==tr("Monsters left","剩余怪物"))
    board.toggle.onclick()
    data.phase,data.wave="build",1
    menu:Apply(data)
    assert(board.folded and not board.summary.shown and not menu.tip.shown)
    board.toggle.onclick()
    assert(not board.rows[1][1].buff:IsVisible(),"previous wave buff still visible")
    data.n,data.lane,data.me,data.paused=1,nil,0,true
    menu:Apply(data)
    assert(board.rows[1][1]:IsVisible() and not board.rows[1][1].mine.shown)
    assert(not board.rows[2][2]:IsVisible())
    board.rows[1][1].ongainfocusfn()
    data.phase="lobby"
    menu:Apply(data)
    assert(not board:IsVisible() and not menu.tip.shown)
end
local function verifyMenus()
    local HUD=require("widgets/tlt_hud")
    local D=require("tlt_defs")
    local art=require("tlt_art")
    local saved=l.hand
    for _,screen in ipairs(screens) do
        width,height=unpack(screen)
        local menu=HUD(noop)
        menu:SetScale(math.min(width/1280,height/720))
        for _,first in ipairs({1,7}) do
            l.hand={}
            for i=1,6 do l.hand[i]=first+i-1 end
            d.station=1
            menu:Apply(d)
            for i,button in ipairs(menu.cards) do
                local id=l.hand[i]
                assert(button.model.art==art.Get("guard",id))
                assert(button.element==D.units[id].element and button.elementIcon:IsVisible())
                assert(button.price:GetString()==tostring(D.units[id].cost))
                verifyPortrait(button)
                for level=1,3 do
                    l.board[1]={id=id,level=level}
                    if level==1 then menu:Pick(1) else menu:Apply(d) end
                    verifyPortrait(menu.editor.unit)
                    assert(menu.editor.unit.element==button.element)
                    local model=menu.editor.unit.model
                    assert(model.art==art.Get("guard",id,false,level))
                    assert(model.art==button.model.art)
                    local anim=model.anim
                    menu:Apply(d)
                    assert(model.anim==anim, "restarted portrait on unchanged snapshot")
                end
                menu.editClose.onclick()
                l.board[1]=false
            end
        end
        d.station=3
        menu:Apply(d)
        for i,button in ipairs(menu.merc) do
            assert(button.model.art==art.Get("send",i))
            assert(button.element==D.sends[i].element and button.elementIcon:IsVisible())
            button.ongainfocusfn()
            assert(menu.tip.combo:IsVisible() and string.find(menu.tip.match:GetString(),D.elements[button.element].hint,1,true))
            button.onlosefocusfn()
            assert(button.price:GetString()==tostring(D.sends[i].cost))
            assert(button.income:GetString()=="+"..D.sends[i].income)
            verifyPortrait(button)
        end
        d.loads[1]=11
        menu:Apply(d)
        assert(menu.merc[1].enabled and menu.sendTitle:GetString()==tr("Sent 11 / 12","已派 11 / 12"))
        d.loads[1]=12
        menu:Apply(d)
        assert(menu.sendTitle:GetString()==tr("Sent 12 / 12","已派 12 / 12"))
        for _,b in ipairs(menu.merc) do assert(not b.enabled) end
        d.n,d.loads[2]=2,0
        menu:Apply(d)
        menu.targets[2].onclick()
        assert(menu.target==2 and menu.merc[1].enabled and menu.sendTitle:GetString()==tr("Sent 0 / 12","已派 0 / 12"))
        menu.targets[1].onclick()
        assert(not menu.merc[1].enabled)
        d.n,d.loads[1],d.loads[2]=1,0,nil
        for j=1,12 do l.incoming[j]=1 end
        for i,w in ipairs(D.waves) do
            local p=plan[i].preview
            d.wave,d.waveElements,d.nextElements=i,p,plan[i+1] and plan[i+1].preview
            menu:Apply(d)
            verifyPortrait(menu.preview,true)
            checkIcon(menu.preview.elements[1],p.a)
            checkIcon(menu.preview.elements[2],p.b)
            assert(menu.preview.model.element==p.boss)
            menu.preview.ongainfocusfn()
            local tip=menu.waveInfo
            assert(tip:IsVisible() and not menu.tip.shown and tip.title:GetString()==w.name)
            checkIcon(tip.first,p.a)
            checkIcon(tip.second,p.b)
            assert(tip.first.count:GetString()==D.elements[p.a].name.."×"..p.na)
            assert(tip.second.count:GetString()==D.elements[p.b].name.."×"..p.nb)
            assert(tip.total:GetString()==tr(w.count.." per lane","每路 "..w.count.." 名"))
            assert(tip.extra:GetString()==tr("Incoming +12","本路增援 +12"))
            assert(string.find(tip.matchup:GetString(),T(w.attack).." / "..T(w.armor),1,true))
            assert(tip.rows.boss:IsVisible()==(p.boss~=nil))
            if p.boss then checkIcon(tip.bossIcon,p.boss) end
            for role,spec in pairs(D.Formation(w)) do
                local row=tip.rows[role]
                assert(row:IsVisible() and row.count:GetString()=="×"..spec.count)
                assert(row.model.art==art.Get("creep",i,role=="boss",nil,role))
                verifyPortrait(row,44)
                for _,key in ipairs({"hp","damage","range"}) do
                    assert(tonumber(row[key]:GetString())==spec[key])
                end
            end
            local q=d.nextElements
            local nextText=q and D.elements[q.a].name.." + "..D.elements[q.b].name or tr("Final wave","最后一波")
            assert(string.find(tip.forecast:GetString(),nextText,1,true))
            menu.preview.onlosefocusfn()
            assert(not tip.shown)
        end
        l.incoming={}
        verifyBuffs(menu)
        verifyStandings(menu)
        menu:Kill()
    end
    width,height=1280,720
    l.hand,d.station,d.wave=saved,0,1
    d.waveElements,d.nextElements=plan[1].preview,plan[2].preview
end
local function grid(i,expected)
    local x,z=M.Cell(1,1,i)
    for e in pairs(cells) do
        local u,_,v=e.Transform:GetWorldPosition()
        if not e.unit_id and not e.isSigil and u==x+d.cx and v==z+d.cz then
            local a=e.AnimState
            assert(a.light==1 and a.tint[4]>=.9 and e.tint==expected,"grid "..expected)
            return a.tint
        end
    end
    error("missing cell "..i)
end
verifyActors()
verifyMenus()
openStation(1)
assert(countCells()==30)
do
    local b=h.reroll
    local function snapshot(used,gold,notice)
        local lane={}
        for k,v in pairs(l) do lane[k]=v end
        lane.rerollsUsed,lane.gold,lane.bought=used,gold,true
        lane.hand=used%2==0 and {1,2,3,4,5,7} or {1,7,8,9,10,11}
        d.lane,d.notice=lane,notice
        push(d)
        d.lane,d.notice=l,nil
    end
    assert(b.count:GetPosition().x>0 and b.count:GetPosition().y>0 and b.label:GetPosition().y < -32)
    snapshot(0,0)
    assert(b.enabled and b.count:GetString()=="5/5" and b.label:GetString()==tr("Free","免费") and not b.coin.shown)
    local before=#sent
    h.cards[1].onclick()
    aim(3)
    assert(select(2,countCells()))
    b.onclick()
    last("reroll",0)
    assert(h.buy==1 and not b.enabled)
    snapshot(1,19)
    assert(not h.buy and not select(2,countCells()))
    assert(b.count:GetString()=="4/5" and b.label:GetString()=="20" and b.coin.shown)
    now=now+.5
    h:OnUpdate()
    assert(not b.enabled)
    b.onclick()
    assert(#sent==before+1)
    snapshot(1,20)
    h.cards[1].onclick()
    b.onclick()
    last("reroll",1)
    snapshot(1,19,"gold")
    assert(h.buy==1 and h.message:GetString()==tr("Not enough gold","金币不足"))
    now=now+.5
    h:OnUpdate()
    for used=1,4 do
        snapshot(used,100)
        if not h.buy then h.cards[1].onclick() end
        assert(b.enabled and b.count:GetString()==(5-used).."/5")
        local calls=#sent
        b.onclick()
        last("reroll",used)
        snapshot(used+1,80)
        b.onclick()
        assert(#sent==calls+1 and not h.buy)
        now=now+.5
        h:OnUpdate()
    end
    assert(not b.enabled and b.count:GetString()=="0/5" and b.label:GetString()==tr("Out","用尽") and not b.coin.shown)
    point=nil
    push(d)
end
for i=1,30 do
    local rgb=grid(i,"empty")
    assert(rgb[2]>.9 and rgb[3]==1 and rgb[1]<.6)
end
aim(2)
local white=grid(2,"hover")
assert(white[1]==1 and white[2]==1 and white[3]==1)
h.cards[1].ongainfocusfn()
assert(h.tip.shown and string.find(h.tip.lines[1]:GetString(),tr("Stoneguard","岩甲守卫"),1,true))
assert(h.tip.combo:IsVisible() and string.find(h.tip.match:GetString(),tr("Fire ×1.5","融化 ×1.5"),1,true))
h.cards[1].onlosefocusfn()
assert(not h.tip.shown)
h.cards[1].onclick()
aim(1)
local n,ghost=countCells()
assert(n==30 and ghost.unit_id==1 and ghost.AnimState.tint[4]<1)
assert(ghost.level==1 and ghost.AnimState.bank=="rocky" and ghost.AnimState.animation=="idle_loop")
assert(ghost.sigil.AnimState.animation=="ice" and next(ghost.AnimState.accents))
local green=grid(1,"good")
assert(green[2]==1 and green[1]<.2)
local sentBefore=#sent
over=true
assert(not click(true))
over=nil
focus=true
assert(not click(true))
focus=false
assert(#sent==sentBefore)
assert(click(true))
last("buy",1,1)
l.board[1]={id=1,level=1}
push(d)
assert(h.buy==1)
aim(12)
local gold=grid(1,"full")
assert(gold[1]==1 and gold[2]>.5 and gold[3]<.2)
assert(click(true))
last("buy",12,1)
h.cards[3].onclick()
aim(22)
assert(click(true))
last("buy",22,3)
aim(1)
local _,red=countCells()
assert(red.AnimState.tint[2]<.5)
assert(grid(1,"bad")[2]<.2)
assert(click(false))
last("close")
d.station=0
point=nil
push(d)
assert(not h.buy and not h.move and not h.cell and not next(cells))
aim(1)
assert(click(true))
assert(h.upgrade.enabled and h.editor.shown)
h:OnUpdate()
assert(grid(1,"selected")[2]>gold[2])
h.upgrade.onclick()
last("upgrade",1)
l.board[1].level=2
push(d)
assert(h.editor.unit.model.art.idle=="idle_loop")
h.moveButton.onclick()
aim(30)
local _,moving=countCells()
assert(moving.level==2 and moving.AnimState.animation=="idle_loop")
assert(moving.AnimState.scale[1]==h.editor.unit.model.art.size*1.085)
l.board[1].level=3
push(d)
local _,changed=countCells()
assert(not moving:IsValid() and changed.level==3 and changed.AnimState.animation=="idle_loop")
assert(changed.AnimState.scale[1]==h.editor.unit.model.art.size*1.17)
assert(click(true))
last("move",1,30)
click(false)
openStation(2)
h.worker.onclick()
last("worker")
h.tech.onclick()
last("tech")
openStation(3)
h.targets[1].onclick()
h.merc[1].onclick()
last("send",1,1)
openStation(4)
h.king[2].onclick()
last("king",2)
h.ready.onclick()
last("ready")
d.station=0
l.ready=true
push(d)
assert(not next(cells))
assert(not ThePlayer.HUD:OnControl(35,true))
local initialInputs=walkInputs
h.views[2][0].onclick()
last("view",2,0)
d.viewside,d.viewlane,d.inlane=2,0,false
ThePlayer.Transform:SetPosition(d.cx,0,d.cz-55)
push(d)
assert(not next(cells))
h.home.onclick()
last("view",1,1)
h.reset.onclick();h.reset.onclick()
last("reset")
d.phase="fight"
d.epoch=3
push(d)
assert(not h.stations[1].shown and h.map.shown)
do
    local effects={}
    for i=1,6 do effects[i]={i,i*20,0,30} end
    C.Effects(effects)
    C.Effects(effects)
    local n=0
    for e in pairs(cells) do if e.child then n=n+1 end end
    assert(n==6,"local reaction de-duplication")
    now=now+1
    h:OnUpdate()
    assert(not next(cells),"expired labels")
end
-- Moving and camera adjustments survive every server update and wave change.
for _,screen in ipairs(screens) do
    width,height=unpack(screen)
    for _,heading in ipairs({0,45,90,135,180,225,270,315}) do
        TheCamera:SetHeadingTarget(heading)
        TheCamera:SetDistance(21+heading/45)
        local direction=TheCamera:GetHeadingTarget()
        push(d)
        h:OnUpdate()
        assert(TheCamera:IsControllable() and TheCamera:GetDistance()==21+heading/45)
        assert(TheCamera:GetHeadingTarget()==direction and h.pz>.85)
    end
end
d.lane=nil; d.me=0; d.viewlane=0; d.phase="build"
d.n=3; d.canClaim=true
d.people[2]={name="电脑 2",ai=true,bot=true}
d.people[3]={name="暂离",ai=false,bot=true}
push(d)
assert(not h.stations[1].shown and h.exit:IsVisible())
assert(h.claim.shown and not h.claim.enabled)
h.views[1][2].onclick()
last("view",1,2)
d.viewside,d.viewlane=1,2
push(d)
assert(h.claim.enabled and h.views[1][2].bot.shown and not h.views[1][1].bot.shown)
h.claim.onclick()
last("claim",2)
d.viewlane=3
push(d)
assert(not h.claim.enabled,"offline seat reserved")
d.paused,d.canClaim=true,false
push(d)
assert(not h.claim.shown)
d.people[2],d.people[3],d.n,d.paused=nil,nil,1,false
d.phase="result"; d.winner=1; d.wave=20
d.people[1]=l; l.name="守军"
push(d)
assert(h.modal.shown and h.title:GetString()==tr("Victory","我方获胜"))
assert(walkInputs==initialInputs)
-- The host may receive the leave response before the mouse moves off
-- the oar. Run the real Widget:Kill/ClearHoverText with the hint still up.
assert(not controls.hover.shown)
h.exit.ongainfocusfn()
assert(h.tip.shown)
h.exit.onclick()
last("leave")
C.Update(nil)
assert(ThePlayer.HUD.OnControl==normalInput and blocked==0 and loco.allow_platform_hopping)
assert(not h.inst:IsValid() and controls.hover.shown and controls.status.shown)
assert(TheCamera:IsControllable() and not next(cells))
-- Re-enter and tear down during a different tooltip without a focus-loss
-- event, as happens when player controls are removed.
d.phase="fight"
push(d)
for w in pairs(controls.children) do if w.name=="TideLegion" then h=w end end
assert(h.inst:IsValid() and not controls.hover.shown and blocked==1)
h.views[2][0].ongainfocusfn()
assert(h.tip.shown)
C.Effects({{3,0,0,32}})
assert(next(cells))
C.Update(nil)
C.Update(nil)
assert(not next(cells),"mid-reaction departure")
assert(not h.inst:IsValid() and controls.hover.shown and controls.status.shown and blocked==0)

-- Exercise the private package with a reserved test domain and a local spy.
-- Keep the same server snapshots for all clients and both language overrides.
local visits,orders={},#sent
function VisitURL(url) visits[#visits+1]=url end
local offer={domain="example.invalid",url="https://example.invalid/"}
local function enter()
    d.phase="lobby"
    push(d)
    for w in pairs(controls.children) do if w.name=="TideLegion" then return w end end
    error("missing lobby")
end
package.loaded.tlt_promotion={domain=offer.domain,url="https://different.invalid/"}
assert(not enter().ad,"mismatched URL and link label")
C.Update(nil)
package.loaded.tlt_promotion=offer
for _,personal in ipairs({"server","en","zh"}) do
    T.Configure(language,personal)
    local en=personal=="en" or personal=="server" and language=="en"
    for _,screen in ipairs(screens) do
        width,height=unpack(screen)
        local count=#visits
        local menu=enter()
        local ad=menu.ad
        assert((ad~=nil)==en)
        assert(menu.modal:IsVisible())
        if ad then
            local y=ad:GetPosition().y
            assert(y+32 < -224 and y-32 > -360,"promotion clips or overlaps the lobby")
            assert(ad.link:GetText()==offer.domain and ad.link:IsVisible() and not ad.prompt:IsVisible())
            ad.prompt.open.onclick()
            ad.link.onclick()
            push(d)
            assert(ad.prompt:IsVisible() and not menu.primary:IsVisible() and not ad.link:IsVisible())
            assert(ad.prompt.address:GetString()==offer.url and #visits==count)
            ad.prompt.cancel.onclick()
            assert(ad.link:IsVisible() and not ad.prompt:IsVisible() and #visits==count)
            local saved=VisitURL
            VisitURL=function() error("overlay unavailable") end
            ad.link.onclick()
            ad.prompt.open.onclick()
            assert(ad:IsVisible() and menu.message:GetString()=="Unable to open the website.")
            VisitURL=saved
            ad.link.onclick()
            d.epoch=d.epoch+1
            push(d)
            assert(ad:IsVisible() and not ad.prompt:IsVisible())
            ad.link.onclick()
        end
        for _,phase in ipairs({"build","fight"}) do
            d.phase=phase
            push(d)
            assert(not menu.modal:IsVisible())
            if ad then
                assert(not ad.link:IsVisible() and not ad.prompt:IsVisible())
                ad.link.onclick()
                ad.prompt.open.onclick()
                assert(#visits==count)
            end
        end
        d.phase="result"
        push(d)
        assert(menu.modal:IsVisible() and (menu.ad~=nil)==en)
        if ad then
            assert(ad.link:IsVisible() and not ad.prompt:IsVisible())
            ad.link.onclick()
            assert(#visits==count)
            ad.prompt.open.onclick()
            ad.prompt.open.onclick()
            assert(#visits==count+1 and visits[#visits]==offer.url and ad:IsVisible())
            ad.link.onclick()
            d.phase="lobby"
            push(d)
            assert(ad:IsVisible() and not ad.prompt:IsVisible())
            ad.link.onclick()
        end
        C.Update(nil)
        assert(not menu.inst:IsValid() and controls.status.shown and blocked==0)
        if ad then
            assert(not ad.prompt.inst:IsValid() and not ad.link.inst:IsValid())
            ad.prompt.open.onclick()
        end
        assert(#visits==count+(en and 1 or 0) and #sent==orders)
    end
end
""")
print(f"HUD [{language}], actors and meters: buffs, 8 standings rows, 12-send limit, 20 mixed previews, 4 sizes, controls, link confirmation and cleanup passed")
