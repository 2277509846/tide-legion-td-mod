-- All seats and ledgers live on the surface shard, keyed by persistent user ID.
-- Physical visits, the roster and network connections have different lifetimes.
local V = require("tlt_visit")
local T = require("tlt_locale")
local Buffs = require("tlt_buffs")
local M = require("tlt_map")
local D = require("tlt_defs")
local R = require("tlt_rules")
local Renderer = require("tlt_renderer")

local function valid(p) return p and p:IsValid() end
local function int(x, lo, hi)
    return type(x)=="number" and x>=lo and x<=hi and x==math.floor(x)
end
local function admin(p)
    if p == ThePlayer then return true end
    local row = TheNet:GetClientTableForUser(p.userid)
    return row ~= nil and row.admin == true
end

local Game = Class(function(self, inst)
    self.inst = inst
    self.visits, self.online, self.roster, self.actors = {}, {}, {}, {}
    self.serial, self.epoch, self.tick = 0, 1, 0
    inst:ListenForEvent("ms_playerleft", function(_, p) self:Disconnect(p) end)
    inst:ListenForEvent("ms_playerjoined", function(_, p)
        p:DoTaskInTime(0, function()
            if self.cx and valid(p) then self:Restore(p) end
        end)
        p:DoTaskInTime(3, function()
            if self.unavailable and valid(p) then
                V.Notify(self,p,self.unavailable)
            end
        end)
    end)
    inst:DoTaskInTime(0, function() self:Setup() end)
end)

function Game:Setup()
    local ok, reason = V.Setup(self)
    if not ok then
        self.unavailable = reason or "未生成潮汐岛，请新建带海洋的默认地表世界。"
        print("[Tide Legion] "..self.unavailable)
        return
    end
    for _, p in ipairs(AllPlayers) do self:Restore(p) end
    self.inst:DoPeriodicTask(.1, function() self:Tick() end)
    print("[Tide Legion] Island ready", self.cx, self.cz, self.state and self.state.phase or "lobby")
end

function Game:Seat(id)
    if not id then return 0 end
    for i, entry in ipairs(self.roster) do
        if entry.id == id then return i end
    end
    return 0
end

function Game:Join(p)
    if self.state or #self.roster>=4 or self:Seat(p.userid)~=0 then return false end
    self.roster[#self.roster+1] = {id=p.userid, name=p:GetDisplayName(), ready=false}
    return true
end

function Game:Unjoin(id)
    local index = self:Seat(id)
    if not self.state and index>0 then
        table.remove(self.roster, index)
        self:Start()
    end
end

function Game:Focus(link, side, lane)
    if V.Watch(self, link.player, side, lane) then
        link.side, link.lane, link.station = side, lane, nil
        return true
    end
    return false
end

function Game:Connect(p, data)
    local id = p.userid
    self.serial = self.serial + 1
    local link = {player=p, ticket=self.serial, serial=0, side=1, lane=0}
    self.visits[id], self.online[id] = data, link
    if self.state then
        local seat = self:Seat(id)
        if seat>0 then self.roster[seat].name = p:GetDisplayName() end
        self:Focus(link, 1, seat>0 and seat or 1)
        if seat>0 and self.paused then
            self.paused = false
            R.OpenBuild(self.state, self.roster)
        end
    else
        self:Join(p)
    end
    self.dirty = true
    self:Broadcast()
    return true
end

function Game:Enter(p)
    if not self.cx or not valid(p) or not p.userid or self.online[p.userid] then return false end
    local data, reason = V.Enter(self, p)
    if not data then
        if reason then V.Notify(self,p,reason) end
        return false, reason
    end
    return self:Connect(p, data)
end

function Game:Restore(p)
    local id = p.userid
    if not id or self.online[id] or not self.visits[id] then return end
    local data = self.visits[id]
    if V.Inside(self,p) and V.Restore(self,p,data) then
        self:Connect(p,data)
    else
        self.visits[id] = nil
        if V.Inside(self,p) then V.Leave(self,p,data) end
    end
end

function Game:CheckPause()
    if not self.state or self.state.phase=="result" or self.paused then return end
    for _,seat in ipairs(self.roster) do
        if not seat.ai and self.online[seat.id] then return end
    end
    self.paused = true
    -- Use the shard save path so this checkpoint follows world rollbacks.
    self.inst:PushEvent("ms_save")
end

function Game:Disconnect(p)
    local id = p.userid
    if not id or not self.online[id] or self.online[id].player ~= p then return end
    self.online[id] = nil
    self:Unjoin(id)
    self:CheckPause()
    self.dirty = true
end

function Game:Leave(p)
    local id = p.userid
    if not id or not self.online[id] then return end
    local data = self.visits[id]
    self.visits[id] = nil
    V.Leave(self,p,data)
    self:Disconnect(p)
    self.send(p,{present=false})
    self:Broadcast()
end

function Game:Start()
    if self.state or #self.roster==0 then return end
    for _,seat in ipairs(self.roster) do if not seat.ready then return end end
    -- Lobby seats belong to humans. Fill the remaining lanes only once
    -- play starts, so the lobby never requires a computer to ready up.
    for i=#self.roster+1,4 do
        self.roster[i] = {ai=true, name="电脑 "..i}
    end
    self.state = R.New(4, math.random(1,10000000))
    R.OpenBuild(self.state, self.roster)
    self.paused, self.epoch = false, self.epoch+1
    self:Home()
    self.dirty = true
end

function Game:Home()
    for id, link in pairs(self.online) do
        local seat = self:Seat(id)
        if seat>0 or link.lane==0 then self:Focus(link,1,seat>0 and seat or 1) end
    end
end

function Game:Reset()
    local old = self.roster
    self.roster, self.state, self.paused, self.epoch = {}, nil, false, self.epoch+1
    for _, seat in ipairs(old) do
        local link = not seat.ai and self.online[seat.id]
        if link then self:Join(link.player) end
    end
    for id,link in pairs(self.online) do
        link.lane, link.side, link.station = 0,1,nil
        V.Restore(self, link.player, self.visits[id])
    end
    self.dirty = true
end

function Game:CanClaim(me)
    local s = self.state
    if me~=0 or not s or s.phase~="build" or s.prepared or self.paused then return false end
    for _,seat in ipairs(self.roster) do
        if seat.ai then return true end
    end
    return false
end

-- Walking across the island never grants control of the nearest player's
-- ledger. Permissions follow the seat, the real position and the open menu.
local atStation = {buy=1, reroll=1, worker=2, tech=2, send=3, king=4}
local onBoard = {sell=true, move=true, upgrade=true}

function Game:InLane(p, lane)
    local x, _, z = p.Transform:GetWorldPosition()
    return lane>0 and M.InLane(lane, x-self.cx, z-self.cz)
end

function Game:Accessible(link, lane, kind, opening)
    local s = self.state
    if not s or s.phase~="build" or self.paused or s.prepared or lane<1
        or s.teams[1].lanes[lane].ready then return false end
    local row = self.stations and self.stations[lane]
    local ent = row and row[kind]
    if not valid(ent) or not ent:HasTag("tlt_station")
        or not ent:HasTag("tlt_lane_"..lane) or not ent:HasTag("tlt_kind_"..kind) then return false end
    if kind==1 and not opening then return self:InLane(link.player, lane) end
    return link.player:GetDistanceSqToInst(ent)<=16
end

function Game:Order(link, op, a, b)
    local p, s = link.player, self.state
    local i = self:Seat(p.userid)
    if op=="reset" and admin(p) then
        self:Reset()
        return true
    elseif op=="close" then
        link.station = nil
        return true
    elseif not s then
        if op=="join" then return self:Join(p), "参战席已满" end
        if op=="unjoin" then self:Unjoin(p.userid) return true end
        if op=="ready" and i>0 then
            self.roster[i].ready = not self.roster[i].ready
            self:Start()
            return true
        end
    elseif op=="claim" then
        if not self:CanClaim(i) or not int(a,1,s.n) or not self.roster[a].ai then
            return false, "仅观众可在准备期接手空缺的电脑席位"
        end
        if not self:Focus(link,1,a) then return false, "暂时无法前往兵营" end
        -- Keep the same ledger, hand and board. A disconnected claimant
        -- retains ownership just like a player who joined in the lobby.
        self.roster[a] = {id=p.userid, name=p:GetDisplayName(), ready=false}
        s.teams[1].lanes[a].ready = false
        return true
    elseif op=="view" and s.phase~="result" and int(a,1,2) and int(b,0,s.n) then
        return self:Focus(link,a,b), "观战位置暂不可用"
    elseif op=="again" and s.phase=="result" then
        self:Reset()
        return true
    elseif i>0 and not self.paused and s.phase=="build" and not s.prepared then
        if op=="open" then
            if b~=i then return false, "请使用自己兵线的建筑" end
            if s.teams[1].lanes[i].ready then return false, "请先取消准备" end
            if not int(a,1,4) or not self:Accessible(link,i,a,true) then
                return false, "请再靠近建筑，右键打开"
            end
            link.station = a
            return true
        end
        local need = atStation[op]
        if need then
            if link.station~=need then return false, "请先右键打开对应建筑" end
            if not self:Accessible(link,i,need,false) then
                link.station = nil
                return false, "已走远，请重新靠近建筑"
            end
        elseif onBoard[op] and not self:InLane(p,i) then
            return false, "请回到自己的布阵区"
        elseif op=="ready" then
            link.station = nil
        end
        return R.Act(s,1,i,op,a,b)
    end
    return false, "当前阶段不能这样操作"
end

-- The RPC never supplies identity, prices, balances or world coordinates.
function Game:Request(p,op,a,b,ticket,epoch,serial)
    if not valid(p) or not p.userid or type(op)~="string" then return end
    local link = self.online[p.userid]
    if not link or link.player~=p then return end
    if op=="sync" then self:Send(link) return end
    if ticket~=link.ticket or not int(serial,1,2147483647) or serial<=link.serial then return end
    link.serial = serial
    if op=="leave" then self:Leave(p) return end
    if epoch~=self.epoch or not int(a,0,30) or not int(b,0,30) then
        self:Send(link,"指令已过期，已同步战况")
        return
    end
    if not V.Inside(self,p) then self:Leave(p) return end
    local ok, reason = self:Order(link,op,a,b)
    if not ok then self:Send(link,reason or "无法执行指令") return end
    if op=="open" or op=="close" or op=="view" or op=="buff" then
        self:Send(link)
        return
    end
    self.dirty = true
    self:Broadcast()
end

-- One public snapshot per broadcast. The private wallet, hand, queues and
-- board remain scoped to the commander in View.
function Game:Standings()
    local s = self.state
    if not s or s.phase=="result" then return end
    local fight = s.phase=="fight"
    local sides = {}
    for side,team in ipairs(s.teams) do
        local lanes = {}
        sides[side] = {lanes=lanes, remaining=fight and 0 or nil}
        for i,lane in ipairs(team.lanes) do
            local seat = side==1 and self.roster[i]
            local ai = side==2 or seat.ai==true
            lanes[i] = {
                name=ai and T(side==1 and "电脑 %d" or "敌军电脑 %d",i) or seat.name, ai=ai,
                buff=fight and lane.buff or nil,
                bot=ai or not self.online[seat.id],
                workers=lane.workers, tech=lane.tech, income=lane.income,
                woodIncome=D.Wood(lane.workers,lane.tech), remaining=fight and 0 or nil,
            }
        end
    end
    if fight then
        -- A leak moves to zone 0, but retains its original defending side
        -- and lane until it dies. The deployment queues are empty by now.
        for _,u in ipairs(s.units) do
            if u.enemy and u.hp>0 then
                local team = sides[u.side]
                local lane = team.lanes[u.lane]
                lane.remaining = lane.remaining+1
                team.remaining = team.remaining+1
            end
        end
    end
    return sides
end

function Game:View(link,standings)
    local s, p = self.state, link.player
    -- During combat the deployment queues have already been consumed.
    local deployment = s and (s.checkpoint or s)
    local me = self:Seat(p.userid)
    local side,lane = link.side,link.lane
    if s then
        local x,_,z = p.Transform:GetWorldPosition()
        x,z = x-self.cx,z-self.cz
        side = z<0 and 2 or 1
        lane = 0
        if math.abs(z)<43 then
            for i=1,s.n do
                local lx = M.Look(side,i)
                if math.abs(lx-x)<=12.5 then lane=i break end
            end
        end
    end
    local d = {present=true, ticket=link.ticket, epoch=self.epoch,
        cx=self.cx, cz=self.cz, me=me, n=#self.roster, viewside=side, viewlane=lane,
        station=link.station or 0, inlane=me>0 and self:InLane(p,me), canClaim=self:CanClaim(me),
        admin=admin(p), phase=s and s.phase or "lobby", wave=s and s.wave or 1,
        time=s and math.ceil(s.time or 0) or 0, paused=self.paused or false,
        people={}, loads={}, kings={}}
    for i,seat in ipairs(self.roster) do
        local l = s and s.teams[1].lanes[i]
        d.people[i] = {name=seat.ai and T("电脑 %d",i) or seat.name, ready=(not s and seat.ready) or (l and l.ready) or false,
            ai=seat.ai==true, bot=seat.ai or not self.online[seat.id],
            kills=l and l.kills or 0, leaks=l and l.leaks or 0,
            sent=l and l.sent or 0, support=l and l.support or 0, income=l and l.income or 0}
        if s then d.loads[i] = #deployment.teams[2].lanes[i].incoming end
    end
    if s then
        d.winner = s.winner
        d.standings = standings or self:Standings()
        d.waveElements = s.wavePlan[s.wave].preview
        local upcoming = s.wavePlan[s.wave+1]
        d.nextElements = upcoming and upcoming.preview
        for i,t in ipairs(s.teams) do
            local k = t.king
            d.kings[i] = {hp=k.hp, maxhp=k.maxhp, levels=k.levels, leaks=t.leaks}
        end
        if me>0 then
            local l = s.teams[1].lanes[me]
            d.lane = {gold=l.gold, wood=l.wood, income=l.income, workers=l.workers, tech=l.tech,
                buff=l.buff, buffOptions=Buffs.Offer(s,me),
                hand=l.hand, board=l.board, incoming=deployment.teams[1].lanes[me].incoming, rerollsUsed=l.rerollsUsed,
                bought=l.bought, ready=l.ready, kills=l.kills, leaks=l.leaks, sent=l.sent, support=l.support}
        end
    end
    return d
end

function Game:Send(link,notice,standings)
    local d = self:View(link,standings)
    d.notice = T.Code(notice)
    self.send(link.player,d)
end

function Game:Broadcast()
    local standings = self:Standings()
    for _,link in pairs(self.online) do
        if valid(link.player) then self:Send(link,nil,standings) end
    end
end

function Game:Tick()
    self.tick = self.tick+1
    for _, link in pairs(self.online) do
        local p = link.player
        if not valid(p) then self:Disconnect(p)
        elseif not V.Inside(self,p) or p:HasTag("playerghost") then self:Leave(p)
        elseif link.station and not self:Accessible(link,self:Seat(p.userid),link.station,false) then
            link.station = nil
            self:Send(link)
        end
    end
    local s = self.state
    if s and not self.paused and s.phase~="result" then
        local prev, wave = s.phase, s.wave
        local bots = {}
        for i,seat in ipairs(self.roster) do bots[i] = seat.ai or not self.online[seat.id] end
        R.Step(s,.1,bots)
        if s.reactions then
            if self.sendFx then Renderer.Reactions(self,s.reactions) end
            s.reactions = nil
        end
        if prev~=s.phase or s.wave~=wave then
            if s.phase=="build" then R.OpenBuild(s,self.roster) end
            self.epoch, self.dirty = self.epoch+1, true
            -- Round changes never move a commander or reset their camera.
            for _, link in pairs(self.online) do link.station=nil end
        end
    end
    if self.dirty or (s and s.phase=="fight" and not self.paused) then
        Renderer.Refresh(self)
    end
    if self.dirty or self.tick%10==0 then self:Broadcast() end
    self.dirty = false
end

function Game:OnSave()
    if not self.state and not next(self.visits) then return end
    return {version=1, state=self.state and R.Snapshot(self.state),
        roster=self.state and self.roster or {}, visits=self.visits, serial=self.serial}
end

function Game:OnLoad(data)
    if not data or data.version~=1 then return end
    self.state, self.roster, self.visits = R.Load(data.state), data.roster or {}, data.visits or {}
    self.serial, self.dirty = data.serial or 0, true
    self.paused = self.state~=nil and self.state.phase~="result"
end

return Game
