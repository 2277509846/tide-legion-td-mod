-- Run with Lua 5.1 from the project root. Keep engine stubs local to this test.
local root = "tide_legion_td/"
local function module(path, env)
    return setfenv(assert(loadfile(root .. path .. ".lua")), env)()
end
local layout, preinit = {}, nil
local env = setmetatable({
    GLOBAL = { LAYOUT = { STATIC = 1 } },
    WORLD_TILES = { GRASS=1, PEBBLEBEACH=2, ROAD=3, BRICK=4, CHECKER=15, ROCKY=6, SCALE=17, LAVAARENA_FLOOR=33 },
    AddLevelPreInitAny = function(fn) preinit = fn end,
}, { __index = _G })
local map = module("scripts/tlt_map", env)
local locale = module("scripts/tlt_locale", env)
env.require = function(name)
    if name == "tlt_map" then return map end
    if name == "tlt_locale" then return locale end
    assert(name == "map/layouts")
    return { Layouts = layout }
end
module("modworldgenmain", env)
for _, other in ipairs({
    { location="cave" },
    { location="forest", overrides={ task_set="default", has_ocean=false } },
    { location="forest", overrides={ task_set="custom", has_ocean=true } },
}) do
    preinit(other)
    assert(not other.ocean_prefill_setpieces and not other.required_prefabs)
end
local level = {
    location="forest", overrides={ task_set="default", has_ocean=true },
    required_prefabs={"multiplayer_portal"}, ocean_prefill_setpieces={BrinePool1={count=4}},
}
preinit(level)
preinit(level)
assert(level.ocean_prefill_setpieces.BrinePool1.count == 4)
assert(level.ocean_prefill_setpieces.TLT_TideIsland.count == 1)
assert(#level.required_prefabs == 2 and level.required_prefabs[2] == "tlt_anchor")
local island = layout.TLT_TideIsland
assert(#island.ground == 41 and #island.layout.tlt_anchor == 1)
local tiles = env.WORLD_TILES
for i,row in ipairs(island.ground) do
    assert(#row == 41)
    for j, tile in ipairs(row) do
        assert(tile == map.Tile(j-21,21-i))
        if math.min(i,j,42-i,42-j)==1 then assert(tile==0) end
        if tile~=0 then
            local board = tile==5 or tile==7
            assert(island.ground_types[tile] == (board and tiles.LAVAARENA_FLOOR or tile))
        end
    end
end
local function terrain(x,z)
    return map.Tile(math.floor(x/4+.5), math.floor(z/4+.5))
end
local seen = {}
for side = 1,2 do
    local kx, kz = map.Look(side,0)
    assert(kx == 0 and kz == (side == 1 and 55 or -55) and terrain(kx,kz)==4)
    for lane = 1,4 do
        local sx,sz = map.Spawn(side,lane)
        assert(sx == 25*(lane-2.5) and sz == (side==1 and 4 or -4))
        assert(terrain(sx,sz)==3)
        for cell=1,30 do
            local x,z = map.Cell(side,lane,cell)
            local key = x .. "/" .. z
            assert(not seen[key] and terrain(x,z) == (side == 1 and 5 or 7))
            seen[key] = true
        end
    end
end

local V = module("scripts/tlt_visit", env)
local function yes() return true end
local function no() return false end
local function noop() end
local function vec(x,y,z) return {x=x,y=y,z=z} end
-- Simulate a full 2.0 island at a nonzero offset, plus the surrounding sea.
local guard, writes, floor, expected = nil, 0, {}, {}
local function tileKey(x,z) return (150+x)*1000+200-z end
for z=-23,23 do
    for x=-23,23 do
        local k, index = tileKey(x,z), map.Tile(x,z)
        floor[k] = index==5 and tiles.CHECKER or index==7 and tiles.SCALE or index
        expected[k] = island.ground_types[index] or 0
    end
end
local function keep(x,z,tile)
    local key=tileKey(x,z)
    floor[key], expected[key]=tile,tile
end
keep(2,5,tiles.GRASS)             -- custom turf
keep(2,-5,tiles.CHECKER)          -- old design on the opposite side
keep(3,5,tiles.LAVAARENA_FLOOR)   -- partial migration
keep(4,-5,tiles.SCALE)            -- an undertile record, see below
keep(0,0,tiles.CHECKER)           -- lobby
keep(3,3,tiles.SCALE)             -- road
keep(23,-5,tiles.SCALE)           -- outside the island
env.TheWorld = {
    Map={ IsLandTileNoDocksAtPoint=yes, IsPointNearHole=no,
        GetTileCenterPoint=function() return 200,0,300 end,
        GetTileCoordsAtPoint=function(_,x,_,z) return 150+(x-200)/4,200-(z-300)/4 end,
        GetTile=function(_,x,y) return assert(floor[x*1000+y]) end,
        SetTile=function(_,x,y,tile)
            local k=x*1000+y
            assert(tile==tiles.LAVAARENA_FLOOR and expected[k]==tile and floor[k]~=tile)
            floor[k]=tile
            writes=writes+1
        end },
    components={undertile={ GetTileUnderneath=function(_,x,y)
        if x*1000+y==tileKey(4,-5) then return tiles.GRASS end
    end }},
    state={}, ismastersim=true,
    DoPeriodicTask=function(_,_,fn) guard=fn return {} end,
}
env.TheSim = { FindEntities=function() return {} end }
env.Vector3 = vec
-- Instantiate the actual station prefabs, with only the engine rendering
-- APIs mocked out. Each station must be a single pickable network entity.
local function api(t) return setmetatable(t or {}, {__index=function() return noop end}) end
env.TheNet, env.ANIM_ORIENTATION = {IsDedicated=no}, {}
env.MakeObstaclePhysics, env.Asset = noop, function(_, path) return path end
env.Prefab = function(name, fn, assets)
    if name:match("^tlt_station_") then assert(#assets==1) end
    return {name=name, fn=fn}
end
local created=0
env.CreateEntity = function()
    created=created+1
    local x, z
    local inst = {
        IsValid=yes, AddComponent=noop, tags={},
        HasTag=function(self,k) return self.tags[k] end,
        AddTag=function(self,k) self.tags[k]=true end,
        Transform=api({
            SetPosition=function(_,a,_,b) x,z=a,b end,
            GetWorldPosition=function() return x,0,z end,
        }),
        Light=api(), AnimState=api(), MiniMapEntity=api(),
    }
    inst.entity=api({ AddNetwork=function() inst.networked=true end })
    return inst
end
local prefabs = {}
for _,prefab in ipairs({module("scripts/prefabs/tlt_island",env)}) do prefabs[prefab.name]=prefab.fn end
local count = 0
env.SpawnPrefab = function(name)
    local before=created
    local e=prefabs[name]()
    e.prefab=name
    if e:HasTag("tlt_station") then
        assert(created==before+1)
        count=count+1
    end
    return e
end
env.Ents={env.SpawnPrefab("tlt_anchor"), env.SpawnPrefab("tlt_gate")}
env.Ents[1].Transform:SetPosition(200,0,300)
local game = { inst=env.TheWorld, visits={} }
assert(V.Setup(game) and V.Setup(game) and count==16 and guard)
assert(writes==128-4)
for k,tile in pairs(expected) do assert(floor[k]==tile) end
-- Once migrated, even a deliberate return to checker turf must survive.
local saved={}
env.Ents[1]:OnSave(saved)
keep(3,5,tiles.CHECKER)
env.Ents[1]=env.SpawnPrefab("tlt_anchor")
env.Ents[1].Transform:SetPosition(200,0,300)
env.Ents[1]:OnLoad(saved)
game={inst=env.TheWorld,visits={}}
assert(V.Setup(game) and writes==124)
assert(floor[tileKey(3,5)]==tiles.CHECKER)
for lane=1,4 do
    local center = 25*(lane-2.5)
    assert(map.InLane(lane,center-12.25,16) and map.InLane(lane,center+12.25,38))
    assert(not map.InLane(lane,center+12.26,26) and not map.InLane(lane,center,15.99))
    for kind=1,4 do
        local x,z = map.Station(lane,kind)
        assert(x==center+((kind==1 or kind==4) and -9.6 or 9.6) and z==(kind<=2 and 26 or 33))
        assert(terrain(x,z)~=0 and map.InLane(lane,x,z))
        local e=game.stations[lane][kind]
        local a,_,b=e.Transform:GetWorldPosition()
        assert(a==game.cx+x and b==game.cz+z)
        assert(e:HasTag("tlt_lane_"..lane) and e:HasTag("tlt_kind_"..kind))
        assert(e.networked and not e.persists and not e:HasTag("NOCLICK"))
    end
end
assert(not map.InLane(5,62.5,26) and not map.InLane(1.5,-25,26))
env.TheWorld.ismastersim=false
for kind=1,4 do assert(env.SpawnPrefab("tlt_station_"..kind).networked) end
env.TheWorld.ismastersim=true

local function invincible(self) return self.invincible end
local function person()
    local x,z=5,9
    local c = {
        health = setmetatable({IsDead=no, invincible=false}, {__index={IsInvincible=invincible}}),
        playercontroller = {RemotePausePrediction=noop, ResetRemoteController=noop},
        locomotor = { Stop=noop, allow_platform_hopping=true,
            SetAllowPlatformHopping=function(self,v) self.allow_platform_hopping=v end },
        mightiness = { IsPaused=function(self) return self.paused end,
            Pause=function(self) self.paused=true end, Resume=function(self) self.paused=false end },
        inventory = { isopen=true, isvisible=true, IsHeavyLifting=no, GetActiveItem=no,
            Hide=function(self) self.isvisible=false end, Show=function(self) self.isvisible=true end },
        oldager = {year_timer=.82, damage_remaining=3, damage_per_second=2},
        playeractionpicker = { count=0,
            PushBlockAllActionsFilter=function(self) self.count=self.count+1 end,
            PopBlockAllActionsFilter=function(self) self.count=self.count-1 end },
        hunger = { current=112, IsPaused=function(self) return self.paused end,
            Pause=function(self) self.paused=true end, Resume=function(self) self.paused=false end,
            SetCurrent=function(self,n) self.current=n end },
    }
    return {
        components=c, player_classified={oldager_yearpercent={set=noop}},
        IsValid=yes, GetCurrentPlatform=no, GetDistanceSqToInst=function() return 4 end,
        HasTag=function(self,t) return self[t] end, AddTag=function(self,t) self[t]=true end,
        RemoveTag=function(self,t) self[t]=nil end, SnapCamera=noop,
        Transform={ GetWorldPosition=function() return x,0,z end },
        Physics={ Teleport=function(_,u,y,w) x,z=u,w end },
        StopUpdatingComponent=function(_,cmp) cmp.frozen=true end,
        StartUpdatingComponent=function(_,cmp) cmp.frozen=false end,
    }
end
local p = person()
p.components.rider = {IsRiding=yes}
assert(not V.Enter(game,p))
p.components.rider = nil
p.spawnprotection, p.notarget, p.components.health.invincible = true,true,true
local d = assert(V.Enter(game,p))
p.components.health.invincible=false -- ordinary spawn protection expires during the visit
assert(V.Inside(game,p) and p.components.health:IsInvincible())
local x,_,z=p.Transform:GetWorldPosition()
assert(x==game.cx and z==game.cz)
assert(p.components.oldager.frozen and p.components.hunger.paused and not p.components.inventory.isvisible)
assert(not p.components.locomotor.allow_platform_hopping and p.components.mightiness.paused)
assert(not V.Watch(game,p,3,1) and not V.Watch(game,p,1,5))
for lane=1,4 do
    assert(V.Watch(game,p,1,lane))
    local sx,sz=map.Station(lane,1)
    local px,_,pz=p.Transform:GetWorldPosition()
    local dist2=(px-game.cx-sx)^2+(pz-game.cz-sz)^2
    assert(dist2>1.5^2 and dist2<=2.5^2 and map.InLane(lane,px-game.cx,pz-game.cz))
end
assert(V.Watch(game,p,2,4))
game.state = {}
local reconnect = person()
assert(V.Restore(game,reconnect,d) and V.Restore(game,reconnect,d))
local c = reconnect.components
assert(c.playeractionpicker.count==1 and c.health:IsInvincible())
c.hunger.current, c.oldager.damage_remaining = 4,9
V.Leave(game,reconnect,d)
assert(not V.Inside(game,reconnect) and not reconnect.notarget and not c.health:IsInvincible())
assert(c.health.IsInvincible==invincible and not rawget(c.health,"IsInvincible"))
assert(not c.oldager.frozen and c.oldager.damage_remaining==3 and c.hunger.current==112)
assert(c.inventory.isvisible and c.locomotor.allow_platform_hopping and not c.mightiness.paused)
assert(c.playeractionpicker.count==0 and not c.hunger.paused)
local admin = person()
admin.components.health.invincible,admin.notarget = true,true
admin.components.mightiness.paused,admin.components.locomotor.allow_platform_hopping=true,false
local adminData = assert(V.Enter(game,admin))
V.Leave(game,admin,adminData)
assert(admin.components.health.invincible and admin.notarget)
assert(admin.components.mightiness.paused and not admin.components.locomotor.allow_platform_hopping)
p.userid,game.visits.test,env.AllPlayers="test",d,{p}
game.Leave=function(self,player)
    V.Leave(self,player,self.visits[player.userid])
    self.visits[player.userid]=nil
end
guard()
assert(p.components.playeractionpicker.count==1)
p.Physics:Teleport(5,0,9)
assert(not p.components.health:IsInvincible() and not V.Watch(game,p,1,1))
guard()
assert(not p._tlt_visit and not p.notarget and not p._tlt_shield and not game.visits.test)
print("island: worldgen, floor migration, custom turf, 240 cells, 16 icon-free stations, visits and boundaries passed")
