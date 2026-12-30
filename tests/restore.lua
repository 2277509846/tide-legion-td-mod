local g=assert(TheWorld.components.tlt_game)
local s=assert(g.state,"state not restored")
assert(g.paused and s.phase=="build" and s.prepared and s.n==4,"restored")
local rows={}
assert(#s.wavePlan==20,"saved or backfilled schedule")
for i,v in ipairs(s.wavePlan) do rows[i]=table.concat(v.order) end
print("TLT QA wave plan",table.concat(rows,"/"))
if expectLegacy then
    assert(not s.buffOffers and not s.teams[1].lanes[1].buff,"legacy checkpoint")
else
    assert(s.teams[2].lanes[4].sources[1]==1,"saved sender")
    for i=1,4 do rows[i]=table.concat(s.buffOffers[i],",").."-"..s.teams[1].lanes[i].buff.."-"..s.teams[2].lanes[i].buff end
    print("TLT QA saved buffs",table.concat(rows,"/",1,4))
end
assert(#g.roster==4 and g.roster[1].id=="TLT_1" and s.teams[1].lanes[1].board[30],"roster/board")
assert(s.teams[1].lanes[1].income==42 and #s.teams[2].lanes[4].incoming>=1,"restored finances")
local lanes=s.teams[1].lanes
local used=lanes[4].rerollsUsed
assert(used==expectedDraws and lanes[1].rerollsUsed==0,"restored draw count")
local price=require("tlt_defs").RerollCost(used)
assert(price==(expectedDraws==0 and 0 or 20),"restored draw price")
print("TLT QA restored draws and price",used,price)
local gates,stations=0,0
for _,e in pairs(Ents) do
    if e.prefab=="tlt_gate" then gates=gates+1 end
    if e:HasTag("tlt_station") then stations=stations+1 end
end
assert(gates==1 and stations==16,"gate or station duplicate")
print("TLT QA restored paused",gates,s.n,s.wave,stations)

local g=TheWorld.components.tlt_game
local p=SpawnPrefab("wilson")
p.persists=false
p.userid="TLT_1"
p.entity:SetCanSleep(false)
if not p.components.playercontroller then p:AddComponent("playercontroller") end
if not p.components.playeractionpicker then p:AddComponent("playeractionpicker") end
local x,_,z=g.gate.Transform:GetWorldPosition()
p.Physics:Teleport(x+1,0,z)
g.send=function() end
g.sendFx=function() end
assert(g:Enter(p) and not g.paused,"resume")
g:Tick()
assert(g.state.phase=="fight","replay")
assert(g.state.teams[1].lanes[1].income==42,"double income")
local link=g.online[p.userid]
local view=g:View(link)
assert((view.lane.buff==nil)==expectLegacy,"restored buff")
if expectLegacy then for _,u in ipairs(g.state.units) do assert(not u.buff,"legacy replay") end end
assert(view.waveElements==g.state.wavePlan[1].preview and view.nextElements==g.state.wavePlan[2].preview,"restored pairs")
assert(view.standings[1].lanes[1].income==42 and not view.standings[1].lanes[1].bot,"restored panel")
assert(view.standings[2].lanes[4].remaining==require("tlt_defs").waves[1].count+view.loads[4],"restored army")
g:Request(p,"view",2,0,link.ticket,g.epoch,1)
local look=p:GetPosition()
assert(look.z<g.cz-40,"enemy king view")
for i=1,1250 do if g.state.phase~="fight" then break end g:Tick() end
assert(g.state.phase=="build" and g.state.wave==2,"advance")
assert(#g:View(link).lane.buffOptions==3 and not g:View(link).lane.buff,"new offer")
assert(g:View(link).waveElements==view.nextElements,"restored forecast")
assert(p:GetDistanceSqToPoint(look)<.01 and g:View(link).station==0,"no forced return")
g:Request(p,"view",1,1,link.ticket,g.epoch,2)
assert(p:GetDistanceSqToInst(g.stations[1][1])<=16,"return to barracks")
g:Request(p,"open",1,1,link.ticket,g.epoch,3)
assert(g:View(link).station==1,"barracks after restore")
print("TLT QA saved economy, no forced return, barracks")
g:Leave(p)
g:Reset()
g:Tick()
assert(not next(g.actors) and not g.state and not next(g.visits),"cleanup")
g.qaObserver=p

-- Play all four lanes through wave twenty. Let the same takeover logic play
-- the human seats. Render every simulation step, including bosses and kings.
local g=TheWorld.components.tlt_game
g.state=require("tlt_rules").New(4,1)
for i=1,4 do g.roster[i]={id="AUTO_"..i,name="Test "..i} end
local observer=g.qaObserver
assert(g:Enter(observer) and g:Seat(observer.userid)==0,"battle spectator")
local link=g.online[observer.userid]
assert(g:Focus(link,1,2),"spectate lane 2")
local reactions,total={},0
g.sendFx=function(p,ticket,epoch,batch)
    assert(observer==p and ticket==link.ticket and epoch==g.epoch,"effect recipient")
    assert(#batch>0 and #batch<=4,"effect batch")
    local x,_,z=p.Transform:GetWorldPosition()
    for _,v in ipairs(batch) do
        assert((x-g.cx-v[2]/10)^2+(z-g.cz-v[3]/10)^2 < 38.1^2,"effect distance")
        assert(v[4]>0 and v[4]<130,"effect height")
        reactions[v[1]]=true
        total=total+1
    end
end
local high=0
local D=require("tlt_defs")
local buffs=require("tlt_buffs")
for w=1,20 do
    assert(g.state.phase=="build" and g.state.wave==w,"wrong round "..w)
    local view=g:View(link)
    assert(view.waveElements==g.state.wavePlan[w].preview and (view.nextElements~=nil)==(w<20),"pair preview")
    g:Tick()
    assert(g.state.phase=="fight","start wave "..w)
    local pair=view.waveElements
    local formation,counts=D.Formation(D.waves[w]),{melee=0,ranged=0,boss=0}
    for _,u in ipairs(g.state.units) do
        if u.kind=="creep" then
            assert((u.element==pair.a or u.element==pair.b) and (not u.boss or u.element==pair.boss),"wave elements")
            local spec=formation[u.role]
            local id=g.state.teams[3-u.side].lanes[u.lane].buff
            assert(id and u.buff==(buffs.defs[id].offense and id or nil),"creep buff")
            local hp=u.buff==buffs.COLOSSUS and math.floor(spec.hp*(100+buffs.defs[id].value)/100+.5) or spec.hp
            assert(u.range==spec.range and u.maxhp==hp and u.damage==spec.damage,"formation stats")
            counts[u.role]=counts[u.role]+1
        end
    end
    for role,spec in pairs(formation) do assert(counts[role]==8*spec.count,"group total") end
    high=math.max(high,#g.state.units)
    for i=1,1250 do if g.state.phase~="fight" then break end g:Tick() end
    if w%5==0 then print("TLT QA boss",w,g.state.phase,high) end
end
assert(g.state.phase=="result" and g.state.winner~=nil,"final")
for id=1,6 do assert(reactions[id],"missing reaction "..id) end
print("TLT QA all six reactions delivered to spectator",total)
g:Leave(observer)
observer:Remove()
g.qaObserver=nil
g.sendFx=function() end
g:Reset()
g:Tick()
assert(not next(g.actors),"leftover actors")
print("TLT PASS restore")
