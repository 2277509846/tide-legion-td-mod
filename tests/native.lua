-- The runner sends each paragraph to a clean offline cluster's console.
local g=assert(TheWorld.components.tlt_game)
local m=require("tlt_map")
local n=0
for x=-20,20 do for z=-20,20 do
    if m.Tile(x,z)>0 then
        assert(TheWorld.Map:IsLandTileNoDocksAtPoint(g.cx+4*x,0,g.cz+4*z),"island alignment")
        n=n+1
    end
end end
assert(g.gate and g.gate:IsValid() and g.postern and n>1000,"entrance")
local total=0
for _,ent in pairs(Ents) do if ent:HasTag("tlt_station") then total=total+1 end end
assert(total==16,"station count")
for i=1,4 do for k=1,4 do
    local e=g.stations[i][k]
    local x,z=m.Station(i,k)
    assert(e and e:IsValid() and e:HasTag("tlt_lane_"..i) and e:HasTag("tlt_kind_"..k),"station tags")
    assert(not e.persists and not e:HasTag("NOCLICK") and e:GetDistanceSqToPoint(g.cx+x,0,g.cz+z)<.01,"station placement")
end end
g.qa={people={},views={}}
g.send=function(p,data) g.qa.views[p.userid]=require("json").decode(require("json").encode(data)) end
g.sendFx=function() end
print("TLT QA island",n,g.cx,g.cz)

-- 8 lanes at the shared reinforcement limit, all board cells occupied.
local g=TheWorld.components.tlt_game
local R,B,render,art=require("tlt_rules"),require("tlt_battle"),require("tlt_renderer"),require("tlt_art")
local s=R.New(4,1)
local sim={cx=g.cx,cz=g.cz,tick=1,state=s,actors={},roster={},online={}}
s.wave,s.phase,s.time=19,"fight",120
for i=1,4 do sim.roster[i]={name="Test "..i,ai=true} end
for side,team in ipairs(s.teams) do
    for index,lane in ipairs(team.lanes) do
        lane.buff=side==1 and 8+index or index
        for i=1,30 do lane.board[i]={id=(i-1)%12+1,level=(i-1)%3+1} end
        for i=1,12 do lane.incoming[i],lane.sources[i]=(i-1)%6+1,(i-1)%4+1 end
    end
end
B.Start(s)
render.Refresh(sim)
assert(#s.units==466,"full complement")
for _,u in ipairs(s.units) do
    local actor=sim.actors[u.uid]
    assert(actor:IsValid() and actor.art==art.Get(u.kind,u.id,u.boss,u.level,u.role),"combat art")
end
local stats=g.Standings(sim)
for side=1,2 do
    assert(stats[side].remaining==112,"team total")
    for i=1,4 do assert(stats[side].lanes[i].remaining==28,"lane count") end
end
for t=2,100 do
    sim.tick=t
    if B.Tick(s) then break end
    render.Refresh(sim)
end
local shots=0
for _,u in ipairs(s.units) do
    if u.role=="ranged" then shots=shots+u.attack end
end
assert(shots>0,"no ranged attacks")
sim.state,sim.tick=nil,sim.tick+1
render.Refresh(sim)
assert(not next(sim.actors),"cleanup after peak")
print("TLT QA 466 units, 28 enemies per lane, 112 per team, ranged attacks",shots)

local g=TheWorld.components.tlt_game
local q=g.qa
function q.visit(i)
    local p=SpawnPrefab(i==2 and "wanda" or i==3 and "wolfgang" or "wilson")
    p.userid="TLT_"..i
    p.persists=false
    p.entity:SetCanSleep(false)
    if not p.components.playercontroller then p:AddComponent("playercontroller") end
    if not p.components.playeractionpicker then p:AddComponent("playeractionpicker") end
    p.components.playercontroller:Enable(true)
    p.components.inventory:Open()
    if i==2 then
        q.hat=SpawnPrefab("minerhat")
        assert(p.components.inventory:Equip(q.hat),"equip")
        q.fuel=q.hat.components.fueled.currentfuel
    end
    local x,_,z=g.gate.Transform:GetWorldPosition()
    p.Physics:Teleport(x+1,0,z)
    q.people[i]=p
    local actions=p.components.playeractionpicker:GetRightClickActions(g.gate:GetPosition(),g.gate)
    local pc=p.components.playercontroller
    p._qa_click=pc.OnRemoteLeftClick
    assert(actions[1] and actions[1].action==ACTIONS.TLT_ENTER,"right click gate action")
    assert(actions[1]:Do(),"enter")
    assert(p.components.health:IsInvincible() and p.components.hunger:IsPaused(),"protections")
    assert(p.entity:IsVisible() and p.components.playercontroller:IsEnabled(),"visible and enabled")
    pc:OnRemoteLeftClick(ACTIONS.WALKTO.code,Vector3(x,0,z))
    assert(pc.OnRemoteLeftClick~=p._qa_click and not p.components.locomotor.dest,"late ground click")
    assert(p.components.playeractionpicker:IsBlockingAllActions() and not p.components.locomotor.allow_platform_hopping,"actions blocked")
    if i==3 then assert(p.components.mightiness:IsPaused(),"mightiness") end
    local hp=p.components.health.currenthealth
    p.components.health:DoDelta(-50)
    assert(p.components.health.currenthealth==hp,"damage shield")
    assert(p:HasTag("tlt_visitor") and not p.components.inventory.isvisible,"visitor")
    return p
end

local g=TheWorld.components.tlt_game
local q=g.qa
function q.act(i,op,a,b)
    local p=q.people[i]
    local l=assert(g.online[p.userid],"no link")
    g:Request(p,op,a or 0,b or 0,l.ticket,g.epoch,l.serial+1)
    return q.views[p.userid]
end
function q.walk(i,k,lane)
    local x,_,z=g.stations[lane or i][k].Transform:GetWorldPosition()
    q.people[i].Physics:Teleport(x+1.8,0,z)
end

local g=TheWorld.components.tlt_game
local q=g.qa
q.visit(1)
local data=q.act(1,"ready")
assert(data.n==4 and data.me==1 and data.phase=="build" and not data.canClaim,"solo opening")
for i=1,4 do
    local lane=g.state.teams[1].lanes[i]
    local foe=g.state.teams[2].lanes[i]
    assert(data.people[i].ai==(i>1) and data.people[i].bot==(i>1),"pure AI")
    assert(lane.bought==(i>1) and foe.bought and lane.wood==20 and foe.wood==20,"automatic opening")
end
g:Tick()
assert(next(g.actors),"visible opening")
local p=q.visit(5)
data=q.act(5,"view",1,2)
assert(g:View(g.online[p.userid]).canClaim and data.canClaim and data.me==0 and data.viewlane==2,"claim eligibility")
local h=require("widgets/tlt_hud")(function() end)
h:Apply(data)
assert(h.claim.shown and h.claim.enabled,"claim HUD")
assert(h.standings.body:IsVisible() and h.standings.rows[1][2].bot.shown,"AI on standings")
local lane=g.state.teams[1].lanes[2]
local gold,board,hand=lane.gold,lane.board,lane.hand
data=q.act(5,"claim",2)
assert(data.me==2 and not data.canClaim and not data.people[2].bot and not data.people[2].ai,"claim")
assert(g.state.teams[1].lanes[2]==lane and lane.board==board and lane.hand==hand,"inherited formation")
assert(data.lane.gold==gold and data.lane.wood==20 and not data.lane.ready,"inherited resources")
assert(p:GetDistanceSqToInst(g.stations[2][1])<=16,"claimed barracks")
h:Apply(data)
assert(not h.claim.shown,"claim hidden")
assert(h.standings.rows[1][2].mine.shown and not h.standings.rows[1][2].bot.shown,"takeover on standings")
h:Kill()
g:Reset()
g:Leave(p)
p:Remove()
q.people[5]=nil
g:Tick()
assert(not g.state and #g.roster==1 and not next(g.actors) and not g.visits.TLT_5,"claim cleanup")
print("TLT QA solo AI fill, early builds, spectator HUD, takeover and reset")

local g=TheWorld.components.tlt_game
local q=g.qa
for i=2,5 do q.visit(i) end
print("TLT QA right-click gate, five entries")
assert(q.views.TLT_5.me==0 and #g.roster==4,"spectator")
local hud=require("widgets/tlt_hud")(function() end)
hud:Apply(q.views.TLT_1)
assert(hud.modal.shown,"lobby ui")
for i=1,4 do q.act(i,"ready") end
assert(g.state.phase=="build" and g.state.n==4,"start")
assert(q.views.TLT_1.lane.board[30]==false,"json board")
for k=1,4 do
    q.walk(1,k)
    local data=q.act(1,"open",k,1)
    assert(data.station==k,"open station "..k)
    hud:Apply(data)
    assert(hud.stations[k].shown,"native station menu "..k)
    for i,id in ipairs({data.waveElements.a,data.waveElements.b}) do
        local icon=hud.preview.elements[i]
        assert(icon.element==id and icon:IsVisible(),"missing native pair")
        local state=icon:GetAnimState()
        state:MakeFacingDirty()
        local l,b,r,t=state:GetVisualBB()
        local size=math.max(r-l,t-b)*icon:GetLooseScale()
        assert(size>=18 and size<=22,"native wave icon bounds")
    end
    if k==1 then assert(#hud.cards==6,"six icons") end
    if k==2 then assert(hud.worker.enabled,"native worker") end
    q.act(1,"close")
end
hud:Apply(q.views.TLT_5)
assert(not hud.stations[1].shown and hud.exit.shown,"native spectator")
hud.preview.ongainfocusfn()
assert(hud.waveInfo:IsVisible() and hud.waveInfo.rows.ranged:IsVisible() and not hud.waveInfo.rows.boss.shown,"wave info")
hud.preview.onlosefocusfn()
local board=hud.standings
assert(board.rows[2][4]:IsVisible() and board.rows[1][1].income:GetString()=="40","spectator standings")
board.rows[2][4].ongainfocusfn()
assert(hud.tip.shown and not hud.waveInfo.shown,"standings hover")
board.toggle.onclick()
assert(not board.body.shown and board.folded and not hud.tip.shown,"collapse standings")
hud.exit.ongainfocusfn()
assert(hud.tip.shown,"hovered leave button")
hud:Kill()
assert(not hud.inst:IsValid(),"hovered HUD teardown")
print("TLT QA native HUD, hovered exit cleanup")
print("TLT QA four lanes and spectator")

local skin=require("widgets/tlt_skin")
local root=require("widgets/widget")("portrait test")
local card=skin.portrait(root,0,0,52,52)
local measured=0
for _,batch in ipairs({{"guard",12},{"send",6},{"creep",20}}) do
    for id=1,batch[2] do
        for level=1,(batch[1]=="guard" and 3 or 1) do
            card:Model(batch[1],id,batch[1]=="creep" and id%5==0,level)
            local anim=card.anim
            local l,b,r,t=anim:GetAnimState():GetVisualBB()
            assert(l and b and r and t and r>l and t>b,"no visual bounds "..card.art.bank)
            assert(string.sub(card.art.bank,1,4)~="tlt_","expected native model")
            local u=anim:GetPosition()
            local k=anim:GetLooseScale()
            assert(math.abs(u.x+k*(l+r)/2)<.01 and math.abs(u.y-k*(b+t)/2)<.01,"native centering")
            assert(math.abs(k*math.max(r-l,t-b)-52)<.01,"native fit")
            measured=measured+1
        end
    end
end
root:Kill()
assert(measured==62,"portrait coverage")
print("TLT QA native portraits with engine bounds",measured)

local art=require("tlt_art")
local count=0
for _,batch in ipairs({{"guard",12},{"send",6},{"creep",20,"melee"},{"creep",20,"ranged"},{"creep",4,"boss"}}) do
    for id=1,batch[2] do
        for level=1,(batch[1]=="guard" and 3 or 1) do
            local boss=batch[3]=="boss"
            local a=art.Get(batch[1],boss and id*5 or id,boss,level,batch[3])
            local e=SpawnPrefab(a.six and "tlt_actor_six" or "tlt_actor")
            art.Apply(e.AnimState,a)
            for _,name in ipairs({a.idle,a.walk,a.strike}) do
                for angle=0,359,(a.six and 60 or 90) do
                    e.Transform:SetRotation(angle)
                    e.AnimState:PlayAnimation(name,true)
                    e.AnimState:MakeFacingDirty()
                    local l,b,r,t=e.AnimState:GetVisualBB()
                    local seconds=e.AnimState:GetCurrentAnimationLength()
                    assert(seconds>0 and r>l and t>b,string.format("actor %s %s %d [%g,%g,%g,%g] %g",a.bank,name,angle,l,b,r,t,seconds))
                    count=count+1
                end
            end
            e:Remove()
        end
    end
end
assert(count==1056,"animation coverage")
print("TLT QA native four/six directions, all ranks and actions",count)

local g=TheWorld.components.tlt_game
local q=g.qa
local l=g.state.teams[1].lanes[1]
q.walk(5,1,1)
assert(q.act(5,"open",1,1).station==0,"spectator station")
q.act(5,"buy",1,l.hand[1])
assert(not l.board[1],"spectator buy")
q.walk(1,1,2)
assert(q.act(1,"open",1,2).station==0,"wrong owner")
assert(q.act(1,"open",1,1).station==0,"wrong distance")
q.walk(1,1)
q.act(1,"buy",1,l.hand[1])
assert(not l.board[1],"no open menu")
assert(q.act(1,"open",1,1).station==1,"barracks")
q.walk(1,2)
q.act(1,"buy",1,l.hand[1])
q.act(1,"buy",2,l.hand[1])
assert(l.board[1] and l.board[2],"repeat buy across lane")
q.act(1,"close")
q.act(1,"sell",2)
assert(not l.board[2],"edit without barracks")
local gold=l.gold
local p=q.people[1]
local link=g.online[p.userid]
g:Request(p,"worker",0,0,link.ticket,g.epoch,link.serial)
g:Request(p,"worker",0,0,link.ticket-1,g.epoch,link.serial+1)
g:Request(p,"worker",0,0,link.ticket,g.epoch-1,link.serial+1)
assert(l.gold==gold,"stale RPC")
q.act(1,"move",1,30)
assert(l.board[30] and not l.board[1],"move")
q.act(1,"open",2,1)
local wood=l.wood
q.act(1,"send",1,4)
assert(l.wood==wood,"wrong station")
q.act(1,"worker")
assert(l.workers==2,"worker at lumber station")
q.act(1,"tech")
assert(l.tech==1,"tech at lumber station")
q.walk(1,3)
g:Tick()
assert(q.views.TLT_1.station==0,"close on walk")
q.act(1,"open",3,1)
q.act(1,"send",1,4)
assert(l.wood==0 and q.views.TLT_1.loads[4]==1,"send")
q.act(1,"view",2,0)
assert(q.views.TLT_1.station==0 and not q.views.TLT_1.inlane,"close on jump")
q.act(1,"sell",30)
assert(l.board[30],"remote sale")
q.act(1,"view",1,1)
assert(q.views.TLT_1.inlane and q.act(1,"open",1,1).station==1,"back home")
print("TLT QA 16 stations, security, continuous placement, distance and jumps")

local g=TheWorld.components.tlt_game
local q=g.qa
local buffs=require("tlt_buffs")
local hud=require("widgets/tlt_hud")(function(op,a,b) q.act(1,op,a,b) end)
local data=q.views.TLT_1
local slot,id=buffs.First(g.state,1,true)
local defense=buffs.First(g.state,1,false)
assert(#data.lane.buffOptions==3 and not data.lane.buff,"first offer")
assert(not q.views.TLT_5.lane and q.act(5,"buff",1,1).notice=="phase","observer")
assert(q.act(1,"buff",slot,2).notice=="buff","stale choice")
hud:Apply(data)
local bar=hud.buffs
for i,b in ipairs(bar.options) do
    assert(b:IsVisible() and b.id==data.lane.buffOptions[i],"offer icon")
    b.ongainfocusfn()
    assert(hud.tip.shown,"offer tooltip")
    b.onlosefocusfn()
end
bar.options[defense].onclick()
hud:Apply(q.views.TLT_1)
assert(bar.current:IsVisible() and not bar.options[1].shown,"collapse")
bar.current.onclick()
bar.options[slot].onclick()
hud:Apply(q.views.TLT_1)
assert(bar.current.id==id and q.views.TLT_1.lane.buff==id,"change")
assert(q.views.TLT_1.station==1 and hud.stations[1].shown,"keep barracks open")
q.picked=id
q.away=q.act(3,"buff",1,1).lane.buff
g:Broadcast()
for i=1,5 do
    local d=q.views["TLT_"..i]
    for _,team in ipairs(d.standings) do
        for _,row in ipairs(team.lanes) do assert(not (row.buff or row.buffOptions),"private buffs") end
    end
end
hud:Kill()
print("TLT QA private free buff choice, reselect, station and tooltip")

local g=TheWorld.components.tlt_game
local q=g.qa
local lane=g.state.teams[1].lanes[4]
local k=g.state.teams[1].king
local hp=k.hp
lane.wood=180
q.walk(4,4)
q.act(4,"open",4,4)
for i=1,3 do
    q.act(4,"king",i)
    assert(k.levels[i]==1,"king stat "..i)
end
assert(lane.wood==0 and k.hp>hp and q.views.TLT_1.kings[1].hp==k.hp,"shared king")
q.walk(4,1)
q.act(4,"open",1,4)
local gold=lane.gold
assert(q.act(4,"reroll",0).lane.rerollsUsed==1 and lane.gold==gold,"free draw")
assert(q.act(4,"reroll",0).notice and lane.gold==gold,"stale free draw")
q.act(4,"buy",1,lane.hand[1])
q.act(4,"upgrade",1)
gold=lane.gold
local guard=lane.board[1]
assert(q.act(4,"reroll",1).lane.rerollsUsed==2 and lane.gold==gold-20,"paid draw")
assert(q.act(4,"reroll",1).notice and lane.gold==gold-20,"stale paid draw")
assert(lane.board[1]==guard and guard.level==2 and q.views.TLT_1.lane.rerollsUsed==0,"preserved board and teammate")
print("TLT QA tools, shared king, reroll and upgrades")

local g=TheWorld.components.tlt_game
local q=g.qa
local p=q.people[2]
local before=g.visits[p.userid]
local fuel=q.hat.components.fueled
fuel:DoUpdate(15)
assert(fuel.currentfuel==q.fuel and fuel.rate_modifiers:Get()==0,"equipment paused")
q.act(2,"leave")
assert(p.components.inventory:IsItemEquipped(q.hat) and fuel.rate_modifiers:Get()>0,"equipment restored")
assert(not p:HasTag("tlt_visitor") and not p.components.hunger:IsPaused(),"leave")
assert(p.components.inventory.isvisible and p.components.playercontroller:IsEnabled(),"controls")
assert(p.components.playercontroller.OnRemoteLeftClick==p._qa_click,"clicks restored")
assert(not p.components.playeractionpicker:IsBlockingAllActions(),"release action filter")
assert(p.components.oldager.year_timer==before.age.year,"wanda")
assert(g:Seat(p.userid)==2 and not g.online[p.userid],"reserve")
assert(g:Enter(p),"reenter")
assert(q.views[p.userid].me==2,"seat")
print("TLT QA economy, remote checks, Wanda return")

local g=TheWorld.components.tlt_game
local q=g.qa
local p=q.people[3]
g:Disconnect(p)
assert(not g.online[p.userid] and g.visits[p.userid],"disconnect")
for _,i in ipairs({1,2,4}) do q.act(i,"ready") end
g:Tick()
assert(g.state.phase=="fight" and #g.state.units>50,"wave")
assert(q.views.TLT_1.station==0 and q.act(1,"open",1,1).station==0,"closed in fight")
assert(g.state.teams[1].lanes[3].bought,"bot takeover")
assert(g.state.teams[1].lanes[3].buff==q.away,"offline choice kept")
assert(q.views.TLT_1.people[3].bot and #q.views.TLT_1.lane.incoming==1,"wave info")
assert(q.views.TLT_1.loads[4]>=1,"outgoing reinforcements")
local stats=q.views.TLT_1.standings
assert(stats[1].lanes[3].bot and not stats[1].lanes[3].ai,"offline in standings")
assert(stats[1].lanes[1].remaining==require("tlt_defs").waves[1].count+1,"incoming counted")
assert(stats[2].lanes[4].remaining==require("tlt_defs").waves[1].count+q.views.TLT_1.loads[4],"outgoing counted")

local g=TheWorld.components.tlt_game
local q=g.qa
local stats=q.views.TLT_1.standings
local sent=0
for _,u in ipairs(g.state.units) do
    if u.kind=="creep" and u.side==2 and u.lane==1 then assert(u.buff==q.picked,"attack lane") end
    if u.kind=="send" and u.side==2 and u.lane==4 and u.buff==q.picked then sent=sent+1 end
    if u.kind=="king" then assert(not u.buff,"throne") end
end
assert(sent>=1,"attacking send")
print("TLT QA cross-lane send and disconnected choice")

local g=TheWorld.components.tlt_game
local q=g.qa
local p=q.people[3]
local stats=q.views.TLT_1.standings
local hud=require("widgets/tlt_hud")(function() end)
local view={}
for k,v in pairs(q.views.TLT_5) do view[k]=v end
hud:Apply(view)
local board=hud.standings
for side,team in ipairs(stats) do
    for i,row in ipairs(team.lanes) do
        local icon=board.rows[side][i].buff
        assert(icon:IsVisible() and row.buff==icon.id and row.buff==g.state.teams[side].lanes[i].buff,"reveal")
        icon.ongainfocusfn()
        assert(hud.tip.shown,"revealed tooltip")
        icon.onlosefocusfn()
    end
end
assert(board.rows[1][1].remaining:IsVisible() and tonumber(board.rows[1][1].remaining:GetString())==stats[1].lanes[1].remaining,"combat standings")
board.toggle.onclick()
assert(not board.body.shown and board.summary:IsVisible() and tonumber(board.totals[2]:GetString())==stats[2].remaining,"totals")
view.wave,view.waveElements,view.nextElements=20,g.state.wavePlan[20].preview,nil
hud:Apply(view)
hud.preview.ongainfocusfn()
local info=hud.waveInfo
assert(info.bossFrame:IsVisible() and info.bossIcon.element==view.waveElements.boss,"boss info")
for role,row in pairs(info.rows) do
    local anim=row.model.anim
    local l,b,r,t=anim:GetAnimState():GetVisualBB()
    assert(row:IsVisible() and math.abs(math.max(r-l,t-b)*anim:GetLooseScale()-37)<.1,"mixed model "..role)
end
hud:Kill()
for i=1,5 do
    local d=q.views["TLT_"..i]
    local a,b=g.state.wavePlan[1].preview,g.state.wavePlan[2].preview
    if g.online["TLT_"..i] then
        assert(d.waveElements.a==a.a and d.waveElements.b==a.b and d.waveElements.na==a.na and d.waveElements.nb==a.nb,"pair RPC")
        assert(d.nextElements.a==b.a and d.nextElements.b==b.b,"forecast RPC")
    end
end
g:Restore(p)
assert(q.views.TLT_3.me==3,"reconnect")
for i=1,55 do g:Tick() end
local count=0
local meter=require("tlt_meter")
for _,e in pairs(g.actors) do
    assert(e:IsValid())
    meter.Update(e)
    assert(e.meter and e.meter:IsValid(),"meter")
    if e.element then
        assert(e.sigil and e.sigil:IsValid() and e.sigil.isSigil,"actor mark")
        assert(e.sigil.AnimState:IsCurrentAnimation(require("tlt_defs").elements[e.element].icon),"mark animation")
    else assert(e.art.bank=="Pig_King" and not e.sigil,"king only") end
    count=count+1
end
assert(count>20,"network actors")
print("TLT QA native units",count,g.state.phase,g.state.time)

local g=TheWorld.components.tlt_game
local effects=require("tlt_effects")
local meter=require("tlt_meter")
local art=require("tlt_art")
local D=require("tlt_defs")
local function checkIcon(e,x)
    local a=e.AnimState
    a:MakeFacingDirty()
    local l,b,r,t=a:GetVisualBB()
    -- World AnimState returns scaled world units, UIAnim returns pixels.
    local centre=(l+r)/2*150
    assert(a:GetCurrentAnimationLength()>0 and r>l and t>b and math.abs(centre-x)<3,"icon bounds "..x)
    if x>0 then assert(l*150>(x==228 and 187 or 101),"attachment overlaps health bar") end
end
for i,v in ipairs(D.elements) do
    local e=SpawnPrefab("tlt_actor")
    local boss=art.Get("creep",20,true)
    art.Apply(e.AnimState,boss)
    e:SetProfile(5,2,art.Style(boss,i))
    e:Mark(75,i)
    meter.Update(e)
    local badge,sigil=e.meter.badge,e.sigil
    assert(sigil.AnimState:IsCurrentAnimation(v.icon) and badge.AnimState:IsCurrentAnimation("boss_"..v.icon),"boss attachment")
    checkIcon(badge,228)
    checkIcon(sigil,0)
    e:Mark(75)
    meter.Update(e)
    assert(e.meter.aura==0 and sigil:IsValid(),"attachment cleared")
    e:Mark(75,1+i%4)
    meter.Update(e)
    assert(badge==e.meter.badge and sigil.AnimState:IsCurrentAnimation(v.icon),"icon reuse")
    e:Remove()
    assert(not badge:IsValid() and not sigil:IsValid(),"icon cleanup")
    local regular=SpawnPrefab("tlt_actor")
    regular:SetProfile(3,2)
    regular:Mark(75,i)
    meter.Update(regular)
    assert(regular.meter.badge.AnimState:IsCurrentAnimation("aura_"..v.icon),"regular attachment")
    checkIcon(regular.meter.badge,141)
    regular:Remove()
end
print("TLT QA all 12 element icon animations")
local bursts={}
for i=1,6 do effects.Push(bursts,g.cx,g.cz,{{i,20*i,0,30}}) end
assert(#bursts==6,"reaction variants")
effects.Update(bursts)
effects.Update(bursts,true)
assert(not next(bursts),"reaction cleanup")
print("TLT QA elemental attachments and six native effects")

local g=TheWorld.components.tlt_game
local q=g.qa
for i=1,5 do q.act(i,"leave") end
assert(g.paused and not next(g.online),"pause")
local ss=g:OnSave().state
assert(ss.prepared and ss.phase=="build" and ss.teams[1].lanes[1].board[30],"snapshot")
assert(ss.teams[1].lanes[1].income==42 and #ss.teams[2].lanes[4].incoming>=1,"accounting")
local rows={}
for i,v in ipairs(ss.wavePlan) do rows[i]=table.concat(v.order) end
print("TLT QA wave plan",table.concat(rows,"/"))
assert(ss.teams[2].lanes[4].sources[1]==1 and ss.teams[1].lanes[1].buff==q.picked,"saved send")
for i=1,4 do rows[i]=table.concat(ss.buffOffers[i],",").."-"..ss.teams[1].lanes[i].buff.."-"..ss.teams[2].lanes[i].buff end
print("TLT QA saved buffs",table.concat(rows,"/",1,4))
for _,p in ipairs(q.people) do p:Remove() end
TheWorld:DoTaskInTime(4,function() print("TLT PASS native") end)
