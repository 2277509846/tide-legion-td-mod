-- Player transport and rendering are mocked. The lobby, RPC gate, AI,
-- simulation, state snapshots and seat ownership use the real server code.
package.path = "tide_legion_td/scripts/?.lua;" .. package.path
local M, R = require("tlt_map"), require("tlt_rules")
local D = require("tlt_defs")
local function noop() end
local function yes() return true end
function Class(init)
    local mt = {}
    mt.__index = mt
    return setmetatable(mt, {__call=function(_, ...)
        local obj = setmetatable({}, mt)
        init(obj, ...)
        return obj
    end})
end
TheNet = {GetClientTableForUser=noop}
package.loaded.tlt_visit = {
    Inside=yes, Restore=yes, Leave=noop, Enter=function() return {} end,
    Watch=function(_, p, side, lane)
        if p.blocked then return false end
        p.x, p.z = M.Look(side, lane)
        return true
    end,
}
package.loaded.tlt_renderer = {Refresh=noop}
local Game = require("components/tlt_game")
local function player(i)
    local p = {userid="user_"..i, IsValid=yes, HasTag=noop}
    p.Transform = {GetWorldPosition=function() return p.x or 0, 0, p.z or 0 end}
    function p:GetDisplayName() return "Commander "..i end
    return p
end
local function create(save)
    local g = Game({ListenForEvent=noop, DoTaskInTime=noop,
        PushEvent=function(self, event) assert(event=="ms_save"); self.saved=true end})
    g.cx, g.cz = 0, 0
    g.send = function(p, data) p.view=data end
    if save then g:OnLoad(save) end
    return g
end
local function act(g, p, op, lane, epoch)
    local link = assert(g.online[p.userid])
    g:Request(p, op, lane or 0, 0, link.ticket, epoch or g.epoch, link.serial+1)
    return p.view
end
local function begin(count)
    local g, players = create(), {}
    g:Start()
    assert(not g.state)
    for i=1,count do
        players[i] = player(i)
        assert(g:Enter(players[i]) and players[i].view.n==i)
    end
    for _, p in ipairs(players) do
        assert(not g.state)
        act(g, p, "ready")
    end
    local s, view = g.state, players[1].view
    assert(s.n==4 and view.n==4 and #g.roster==4 and not view.canClaim)
    for i=1,4 do
        local ai = i>count
        local lane, foe = s.teams[1].lanes[i], s.teams[2].lanes[i]
        assert(view.people[i].ai==ai and view.people[i].bot==ai)
        assert(lane.bought==ai and foe.bought and not lane.ready)
        assert(lane.wood==20 and foe.wood==20 and #lane.incoming==0)
        for side,stats in ipairs(view.standings) do
            assert(#stats.lanes==4 and stats.remaining==nil)
            local row=stats.lanes[i]
            local l=s.teams[side].lanes[i]
            assert(row.ai==(side==2 or ai) and row.bot==row.ai)
            assert(row.name==(side==1 and view.people[i].name or "Rival AI "..i))
            assert(not (row.buff or row.buffOptions or row.sources))
            assert(row.workers==l.workers and row.tech==l.tech and row.income==l.income)
            assert(row.woodIncome==D.Wood(l.workers,l.tech) and row.remaining==nil)
            assert(not (row.hand or row.gold or row.wood or row.board or row.incoming or row.id))
        end
    end
    return g, players[1]
end
for i=2,4 do begin(i) end

do
    local game,user=begin(1)
    local observer=player(5)
    assert(game:Enter(observer) and not observer.view.lane)
    local options=user.view.lane.buffOptions
    assert(#options==3 and not user.view.lane.buff)
    local function choose(p,slot,wave)
        local l=game.online[p.userid]
        game:Request(p,"buff",slot,wave,l.ticket,game.epoch,l.serial+1)
        return p.view
    end
    assert(choose(observer,1,1).notice=="phase")
    assert(choose(user,2,2).notice=="buff" and choose(user,4,1).notice=="buff")
    assert(choose(user,1,1).lane.buff==options[1])
    assert(choose(user,3,1).lane.buff==options[3])
    assert(act(game,user,"ready").lane.buff==options[3])
    assert(choose(user,1,1).notice=="unready")
    game:Broadcast()
    for _,d in ipairs({user.view,observer.view}) do
        assert(not (d.buffOffers or d.people[1].buff or d.standings[1].lanes[1].buff))
    end
    game:Tick()
    assert(observer.view.phase=="fight" and not observer.view.lane)
    assert(choose(user,2,1).notice=="phase")
    for side,team in ipairs(observer.view.standings) do
        for i,row in ipairs(team.lanes) do
            assert(row.buff and row.buff==game.state.teams[side].lanes[i].buff)
            assert(not row.buffOptions)
        end
    end
    assert(observer.view.standings[1].lanes[1].buff==options[3])
end

do
    local game,user=begin(1)
    local state=game.state
    state.phase="fight"
    state.units={
        {enemy=true,kind="creep",side=1,lane=4,zone=0,leaked=true,hp=12},
        {enemy=true,kind="creep",boss=true,side=1,lane=4,zone=4,hp=1},
        {enemy=true,kind="send",side=2,lane=1,zone=0,leaked=true,hp=20},
        {enemy=true,kind="send",side=2,lane=3,zone=3,hp=0},
        {enemy=false,kind="guard",side=1,lane=2,zone=0,hp=8},
        {enemy=false,kind="king",side=2,lane=1,zone=0,hp=80},
    }
    game.paused=true
    local stats=game:View(game.online[user.userid]).standings
    assert(stats[1].remaining==2 and stats[1].lanes[4].remaining==2 and stats[1].lanes[2].remaining==0)
    assert(stats[2].remaining==1 and stats[2].lanes[1].remaining==1 and stats[2].lanes[3].remaining==0)
    state.units[1].hp,state.units[2].hp=0,-3
    assert(game:Standings()[1].remaining==0)
    state.phase="result"
    assert(not game:Standings())
end

local g, p = begin(1)
local a, b = player(5), player(6)
local function checkPreview(view, state)
    local function matches(data, row)
        assert(not data.order and data.a==row.preview.a and data.b==row.preview.b)
        assert(data.na==row.preview.na and data.nb==row.preview.nb and data.boss==row.preview.boss)
    end
    assert(not view.wavePlan and not view.seed and view.wave==state.wave)
    matches(view.waveElements, state.wavePlan[state.wave])
    if state.wave==20 then assert(not view.nextElements)
    else matches(view.nextElements, state.wavePlan[state.wave+1]) end
end
checkPreview(p.view, g.state)
local opening = table.concat(g.state.wavePlan[1].order)
local upcoming = table.concat(g.state.wavePlan[2].order)
assert(g:Enter(a) and g:Enter(b) and a.view.canClaim and b.view.canClaim)
checkPreview(a.view, g.state)
assert(act(g,p,"claim",2).notice and p.view.me==1)
assert(act(g,a,"claim",1).notice and act(g,a,"claim",5).notice)
assert(act(g,a,"claim",2,g.epoch-1).notice)
a.blocked=true
assert(act(g,a,"claim",2).notice and g.roster[2].ai)
a.blocked=false
local lane = g.state.teams[1].lanes[2]
local gold, board, hand = lane.gold, lane.board, lane.hand
assert(act(g,a,"claim",2).me==2 and a.view.inlane and not a.view.canClaim)
checkPreview(a.view, g.state)
assert(table.concat(g.state.wavePlan[1].order)==opening)
assert(not a.view.people[2].bot and not a.view.people[2].ai and not a.view.lane.ready)
assert(b.view.standings[1].lanes[2].name==a:GetDisplayName() and not b.view.standings[1].lanes[2].bot)
assert(lane==g.state.teams[1].lanes[2] and lane.gold==gold and lane.hand==hand and lane.board==board)
assert(act(g,b,"claim",2).notice and b.view.me==0)
assert(act(g,a,"claim",3).notice and a.view.me==2)
g:Disconnect(a)
assert(act(g,b,"claim",2).notice and b.view.people[2].bot and not b.view.people[2].ai)
assert(b.view.standings[1].lanes[2].bot and not b.view.standings[1].lanes[2].ai)
g:Leave(p)
assert(g.paused and g.inst.saved and act(g,b,"claim",3).notice and not b.view.canClaim)

-- Carry unspent gold across a pause and reload. A second construction pass
-- would spend it; the lock-in pass may only use the saved wood.
g.state.teams[1].lanes[3].gold=700
g.state.teams[2].lanes[1].gold=700
g = create(g:OnSave())
g:Restore(b)
assert(g.paused and not b.view.canClaim)
assert(g:Enter(p) and not g.paused and b.view.canClaim)
checkPreview(p.view, g.state)
assert(table.concat(g.state.wavePlan[1].order)==opening)
assert(g.state.teams[1].lanes[3].gold==700 and g.state.teams[2].lanes[1].gold==700)
act(g,p,"ready")
g:Tick()
assert(g.state.phase=="fight" and act(g,b,"claim",3).notice and not b.view.canClaim)
assert(g.state.teams[1].lanes[3].gold==700 and g.state.teams[2].lanes[1].gold==700)
assert(g.state.teams[1].lanes[3].sent==1 and g.state.teams[1].lanes[2].sent==1)
g = create(g:OnSave())
g:Restore(p)
g:Restore(b)
assert(not g.paused and g.state.prepared and act(g,b,"claim",3).notice)
g:Tick()
assert(g.state.phase=="fight" and g.state.teams[1].lanes[3].sent==1)
checkPreview(b.view, g.state)
assert(table.concat(g.state.wavePlan[1].order)==opening)
for _=1,1200 do
    if g.state.phase~="fight" then break end
    g:Tick()
end
local lanes = g.state.teams[1].lanes
assert(g.state.wave==2 and b.view.canClaim)
checkPreview(b.view, g.state)
assert(table.concat(g.state.wavePlan[2].order)==upcoming)
assert(lanes[3].workers==2 and lanes[3].developedWave==2 and lanes[3].sent==1)
assert(lanes[2].workers==1 and lanes[2].developedWave==1)
assert(act(g,b,"claim",3).me==3 and b.view.lane.workers==2 and b.view.lane.sent==1)
function a:GetDisplayName() return "重连的指挥官" end
g:Restore(a)
assert(a.view.me==2 and not a.view.people[2].bot)
assert(not a.view.standings[1].lanes[2].bot and not a.view.standings[1].remaining)
assert(b.view.standings[1].lanes[2].name==a:GetDisplayName() and b.view.people[2].name==a:GetDisplayName())
g:Reset()
assert(not g.state and #g.roster==3)
for _, seat in ipairs(g.roster) do assert(not seat.ai and not seat.ready) end

-- A legacy match keeps its original lane count until a new game starts.
local old = R.New(1,123)
old.wave, old.wavePlan = 20, nil
g = create({version=1, state=old, roster={{id=p.userid,name="Legacy"}}})
assert(g:Enter(p) and g.state.n==1 and p.view.n==1)
assert(#p.view.standings[1].lanes==1 and #p.view.standings[2].lanes==1)
checkPreview(p.view, g.state)
assert(p.view.waveElements.boss)
assert(g:Enter(b) and not b.view.canClaim and act(g,b,"claim",2).notice)
g:Reset()
assert(act(g,p,"ready").n==4 and g.state.n==4)
print("seats OK: 1-4 humans, AI construction, claims, reserved lanes, pause, reload and legacy match")
