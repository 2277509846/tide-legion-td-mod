-- Use the game's JSON encoder with two in-memory RPC endpoints.
local actor = {userid="remote"}
local game, order, receive, registerWorld, request, view = {}
local messages, updates, calls = {}, 0, 0
local burst, effects = 0
local alert, speech
function GetModConfigData(key,localOnly)
    if key=="language" then assert(not localOnly) return "zh" end
    assert(key=="language_override" and localOnly)
    return "en"
end
GLOBAL = {TheNet={IsDedicated=function() return false end}, STRINGS={NAMES={}}}
env = _G
package.loaded.tlt_client = {
    Install=function(_,send) request=send end,
    Update=function(d) updates=updates+1 view=d end,
    Effects=function(batch) assert(batch[1][1]==6 and batch[1][3]==-121) burst=burst+1 end,
}
package.loaded.tlt_visit = {Register=function() end}
function Asset() end
function AddPlayerPostInit() end
function AddPrefabPostInit(prefab,fn) assert(prefab=="world") registerWorld=fn end
function AddClientModRPCHandler(ns,key,fn)
    if key=="alert" then alert=fn return end
    if key=="effects" then effects=fn else assert(key=="state") receive=fn end
end
function AddModRPCHandler(ns,key,fn) assert(key=="order") order=fn end
function GetClientModRPC(ns,key) return key end
GetModRPC = GetClientModRPC
function SendModRPCToClient(key,id,...)
    if key=="alert" then assert(id==actor.userid) alert(...) return end
    if key=="effects" then assert(id==actor.userid) effects(...) return end
    assert(key=="state" and id==actor.userid)
    local a={...}
    assert(#a[4]<=800 and validate_utf8(a[4]))
    messages[#messages+1]=a
end
function SendModRPCToServer(key,...) assert(key=="order") order(actor,...) end
function game:Request(p,op,a,b,ticket,epoch,serial)
    calls=calls+1
    assert(p==actor and op=="buy" and a==27 and b==11)
    assert(ticket==7 and epoch==12 and serial==calls)
end
dofile("tide_legion_td/modmain.lua")
local world = {ismastersim=true,components={},
    HasTag=function(_,tag) return tag=="forest" end,
    AddComponent=function(self,name) self.components[name]=game end}
GLOBAL.TheWorld=world
registerWorld(world)
assert(GLOBAL.STRINGS.NAMES.TLT_ACTOR=="Tide Legion")
actor.components={talker={Say=function(_,msg,_,_,_,private) assert(private) speech=msg end}}
GLOBAL.ThePlayer={components=actor.components}
game.sendAlert(actor,"distant")
assert(speech=="Move closer to the Tide Gate")
request("buy",27,11)
assert(calls==0)
local name = string.rep("海岛卫队🌊",130)
local state={present=true,ticket=7,epoch=12,phase="fight",people={{name=name}},lane={board={}}}
state.notice="gold"
state.lane.buffOptions={2,7,1}
state.lane.buff=7
state.standings={}
for side=1,2 do
    local lanes={}
    for i=1,4 do
        lanes[i]={name=side==1 and "决战暗潮群岛🌊"..i or "敌军电脑 "..i,ai=side==2,bot=side==2,
            workers=5,tech=3,woodIncome=65,income=119,remaining=28,buff=i}
    end
    state.standings[side]={lanes=lanes,remaining=112}
end
for i=1,30 do state.lane.board[i]=false end
state.lane.board[1]={id=11,level=3}
game.send(actor,state)
local n=#messages
assert(n>2)
receive(unpack(messages[2]))
receive(unpack(messages[2]))
for i=n,3,-1 do receive(unpack(messages[i])) end
assert(updates==0)
receive(unpack(messages[1]))
assert(updates==1 and view.lane.board[30]==false and view.lane.board[1].level==3)
assert(view.people[1].name==name)
assert(view.notice=="Not enough gold" and view.standings[2].lanes[3].name=="Rival AI 3")
assert(view.lane.buff==7 and view.lane.buffOptions[3]==1 and view.standings[1].lanes[4].buff==4)
assert(view.standings[2].remaining==112 and view.standings[2].lanes[3].remaining==28)
assert(view.standings[1].lanes[4].name=="决战暗潮群岛🌊4" and view.standings[1].lanes[4].income==119)
local batch={{6,30,-121,40}}
game.sendFx(actor,7,12,batch)
game.sendFx(actor,6,12,batch)
game.sendFx(actor,7,11,batch)
assert(burst==1 and updates==1)
request("buy",27,11)
request("buy",27,11)
assert(calls==2)
game.send(actor,state)
receive(unpack(messages[n+1]))
game.send(actor,{present=false})
receive(unpack(messages[#messages]))
for i=1,#messages-1 do receive(unpack(messages[i])) end
request("buy",27,11)
assert(updates==2 and not view and calls==2)
game.sendFx(actor,7,12,batch)
assert(burst==1)
GLOBAL.ThePlayer=actor
game.sendAlert(actor,"wood")
assert(speech=="Not enough wood")
game.send(actor,state)
assert(view==state and updates==3)
game.sendFx(actor,7,12,batch)
state.phase="build"
game.sendFx(actor,7,12,batch)
assert(burst==2 and updates==3)
print("Host delivery, UTF-8 state chunks, duplicate/stale packets and orders passed")
