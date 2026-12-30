-- One fresh Lua 5.1 state per match. Use the real rules and their locked
-- checkpoint rather than emulating AI purchases or rounding in Python.
local D, R, B = require("tlt_defs"), require("tlt_rules"), require("tlt_battle")
local roster, bots = {{ai=true},{ai=true},{ai=true},{ai=true}}, {true,true,true,true}
local sim = {}

local function names(src)
    local out = {}
    for i,v in ipairs(src or {}) do out[i]=v.name end
    return out
end

function sim.catalog()
    local cards = {}
    if package.preload.tlt_buffs then
        local T = require("tlt_locale")
        for id in ipairs(require("tlt_buffs").defs) do cards[id]=T.Buff(id) end
    end
    return {guard=names(D.units), send=names(D.sends), creep=names(D.waves),
        element=names(D.elements), reaction=names(D.reactions), buff=cards}
end

-- Capture king HP before R.Step pays income and heals. For older archives
-- the battle object may already have been discarded on the final tick.
local terminal
local tick = B.Tick
B.Tick = function(s)
    local over = tick(s)
    if over then
        terminal = {s.teams[1].king.hp,s.teams[2].king.hp,timeout=s.time<=0}
    end
    return over
end

local function resolve(s)
    terminal = nil
    local steps,cp=0,s.checkpoint
    while s.phase=="fight" do
        R.Step(s,.1,bots)
        steps=steps+1
        assert(steps<=D.FightLimit*10+1,"fight did not terminate")
    end
    assert(terminal,"missing end of wave")
    local row={steps=steps,timeout=terminal.timeout,teams={},leaks=0}
    for side,t in ipairs(s.teams) do
        local a=cp.teams[side]
        local leaks, hurt=t.leaks-a.leaks,a.king.hp-terminal[side]
        local kingCost=0
        for stat,lv in ipairs(a.king.levels) do
            for n=0,lv-1 do kingCost=kingCost+D.KingCost(stat,n) end
        end
        assert(hurt>=0 and leaks>=0 and terminal[side]>=0)
        row.teams[side]={leaks=leaks,hurt=hurt,hp=terminal[side],maxhp=a.king.maxhp,
            heal=t.king.hp-terminal[side],levels=a.king.levels,kingCost=kingCost}
        row.leaks=row.leaks+leaks
    end
    return row
end

local function guardcost(u)
    local cost=D.units[u.id].cost
    for lv=1,u.level-1 do cost=cost+D.UpgradeCost(u.id,lv) end
    return cost
end

local function ledger(row,cp,s,spawn)
    local w=cp.wave
    row.wave,row.lanes,row.broken,row.enemies=w,{},0,0
    row.boss=D.waves[w].boss
    local p=cp.wavePlan and cp.wavePlan[w].preview
    if p then row.pair=p.a.."-"..p.b end
    local roles={}
    local senders={}
    for side,team in ipairs(cp.teams) do
        for i,lane in ipairs(team.lanes) do
            local later=s.teams[side].lanes[i]
            local ids,orders,cost={},{},0
            for cell=1,30 do
                local u=lane.board[cell]
                if u then
                    ids[#ids+1]={cell,u.id,u.level}
                    cost=cost+guardcost(u)
                end
            end
            for j,id in ipairs(lane.incoming) do
                orders[j]={id,lane.sources and lane.sources[j] or 0}
            end
            local leaks=later.leaks-lane.leaks
            if leaks>0 then row.broken=row.broken+1 end
            row.lanes[#row.lanes+1]={gold=lane.gold,wood=lane.wood,income=lane.income,
                woodYield=D.Wood(lane.workers,lane.tech),workers=lane.workers,tech=lane.tech,
                invest=cost,board=ids,buff=lane.buff,offer=cp.buffOffers and cp.buffOffers[i],
                incoming=orders,leaks=leaks,kills=later.kills-lane.kills,support=later.support-lane.support,
                bounty=later.gold-lane.gold-(s.phase=="result" and 0 or lane.income)}
        end
    end
    local leaks=0
    for _,u in ipairs(spawn) do
        if u.enemy then
            local role=u.kind=="send" and "send" or u.role or (u.boss and "boss" or "ordinary")
            local r=roles[role] or {n=0,leaks=0}
            roles[role]=r
            r.n=r.n+1
            row.enemies=row.enemies+1
            if u.leaked then r.leaks=r.leaks+1 leaks=leaks+1 end
            if u.kind=="send" then
                local slot=(u.side-1)*4+u.lane
                senders[slot]=(senders[slot] or 0)+1
                local order=row.lanes[slot].incoming[senders[slot]]
                assert(order[1]==u.id)
                order[3]=u.leaked or false
            end
        end
    end
    assert(leaks==row.leaks,"leaks out of sync")
    row.roles=roles
end

-- Save only a reference to the *immutable* checkpoint. Every branch loads
-- a fresh copy and takes the prepared path, so no purchases are repeated.
local function branch(cp,side,lane,buff,remove)
    local s=R.Load(R.Snapshot(cp))
    if buff then s.teams[side].lanes[lane].buff=buff end
    R.Step(s,.1,bots)
    assert(s.phase=="fight")
    if remove then
        local u=assert(s.units[remove.index])
        assert(u.uid==remove.uid and u.id==remove.id and u.kind==remove.kind)
        -- Remove after spawning to preserve every other fighter's geometry.
        table.remove(s.units,remove.index)
    end
    return resolve(s)
end

local function verify(a,b)
    assert(a.steps==b.steps and a.timeout==b.timeout,"replay duration mismatch")
    for i,t in ipairs(a.teams) do
        local u=b.teams[i]
        assert(t.hp==u.hp and t.heal==u.heal and t.leaks==u.leaks,"replay result mismatch")
    end
end

local function outcome(row,side)
    local own,opp=row.teams[side],row.teams[3-side]
    return {own=own.leaks,opp=opp.leaks,hurt=own.hurt,inflict=opp.hurt,steps=row.steps}
end

local function cards(result,cp,row)
    local s=result.seed
    local side=1+(s+cp.wave)%2
    local lane=1+(math.floor((s-1)/2)+cp.wave)%4
    local pick=cp.teams[side].lanes[lane].buff
    local trial={wave=cp.wave,side=side,lane=lane,pick=pick,cards={}}
    for _,id in ipairs(cp.buffOffers[lane]) do
        local alt=branch(cp,side,lane,id)
        if id==pick then verify(row,alt) end
        local score=outcome(alt,side)
        score.id=id
        trial.cards[#trial.cards+1]=score
    end
    result.cards[#result.cards+1]=trial
end

function sim.run(seed,opt)
    local s=R.New(4,seed)
    local result={seed=seed,waves={},ticks=0,prep=0,cards={},removals={}}
    local observer=opt.observe and require("observer")
    if observer then observer.start() end
    local checkpoints,pool={},{}
    -- Isolated reservoir sampling across all deployed instances. A heavily
    -- fielded unit still contributes at most one observation per seed.
    local rng=seed%2147483646+1
    local function sample(u,index)
        local key=u.kind..u.id
        local t=pool[key] or {n=0}
        t.n=t.n+1
        rng=(rng*48271)%2147483647
        if rng%t.n==0 then
            t.index,t.uid,t.kind,t.id,t.level=index,u.uid,u.kind,u.id,u.level
            t.wave,t.lane,t.side=s.wave,u.lane,u.side
            t.cost=u.enemy and D.sends[u.id].cost or guardcost(u)
        end
        pool[key]=t
    end
    while s.phase~="result" do
        assert(s.phase=="build" and s.wave==#result.waves+1 and s.wave<=#D.waves)
        if R.OpenBuild then R.OpenBuild(s,roster) end
        result.prep=result.prep+s.time
        R.Step(s,.1,bots)
        assert(s.phase=="fight")
        local cp=s.checkpoint
        local spawn={}
        for i,u in ipairs(s.units) do
            spawn[i]=u
            if opt.units and (u.kind=="guard" or u.kind=="send") then sample(u,i) end
        end
        local row=resolve(s)
        ledger(row,cp,s,spawn)
        result.waves[cp.wave]=row
        result.ticks=result.ticks+row.steps
        if opt.units then checkpoints[cp.wave]=cp end
        if opt.buffs or opt.replay then
            if observer then observer.pause() end
            if opt.buffs then cards(result,cp,row)
            else verify(row,branch(cp)) end
            if observer then observer.resume() end
        end
    end
    if observer then result.stats=observer.stop() end
    if opt.units then
        for _,kind in ipairs({"guard","send"}) do
            for id in ipairs(kind=="guard" and D.units or D.sends) do
                local t=pool[kind..id]
                if t then
                    local cp=checkpoints[t.wave]
                    local row=result.waves[t.wave]
                    local side=kind=="guard" and t.side or 3-t.side
                    local alt=branch(cp,nil,nil,nil,t)
                    t.full,t.less=outcome(row,side),outcome(alt,side)
                    result.removals[#result.removals+1]=t
                end
            end
        end
    end
    local a,b=s.teams[1],s.teams[2]
    local death=a.king.hp==0 or b.king.hp==0
    result.reason=death and "kill" or a.king.hp*b.king.maxhp~=b.king.hp*a.king.maxhp and "hp"
        or a.leaks~=b.leaks and "leaks" or "draw"
    result.winner,result.wave=s.winner,s.wave
    result.first,result.second=a.leaks,b.leaks
    return result
end
return sim
