-- Sent by server.py on new layouts, normal reloads and old test saves.
local g=assert(TheWorld.components.tlt_game)
local m=require("tlt_map")
local tiles={WORLD_TILES.GRASS,WORLD_TILES.PEBBLEBEACH,WORLD_TILES.ROAD,WORLD_TILES.BRICK,WORLD_TILES.LAVAARENA_FLOOR,WORLD_TILES.ROCKY,WORLD_TILES.LAVAARENA_FLOOR}
local function at(x,z) return TheWorld.Map:GetTileAtPoint(g.cx+x,0,g.cz+z) end
local count,ground=0,0
for side=1,2 do for lane=1,4 do for i=1,30 do
    local x,z=m.Cell(side,lane,i)
    assert(at(x,z)==WORLD_TILES.LAVAARENA_FLOOR,"cell floor "..side.."/"..lane.."/"..i)
    count=count+1
end end end
for tx=-m.HALF,m.HALF do for tz=-m.HALF,m.HALF do
    local k=m.Tile(tx,tz)
    if k>0 then
        assert(at(4*tx,4*tz)==tiles[k],"wrong turf "..tx.."/"..tz.." index "..k)
        if k==5 or k==7 then ground=ground+1 end
    end
end end
assert(count==240 and ground==128,"floor size")
print("TLT QA all deployment cells and arena tiles",count,ground)

local T=require("tlt_locale")
local D=require("tlt_defs")
assert(T.en==(expectedLanguage=="en"),"room language")
assert((D.units[1].name=="Stoneguard")==T.en,"catalogue language")
assert((STRINGS.NAMES.TLT_GATE=="Tide Gate")==T.en,"gate language")
for i=1,12 do
    local name,text=T.Buff(i)
    assert(#name>0 and string.find(text,"%",1,true),"buff descriptions")
end
print("TLT QA room language",expectedLanguage,D.units[1].name)
