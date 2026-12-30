"""Sample the actual Lua rules with a private VM. No player data or game assets."""
import gzip
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tests"))
from balancer.engine import Source, native

TRACE = ROOT / ".local" / "video" / "17.json.gz"

# The battle engine discards casualties during Tick. Save the last live pose
# of each actor and the exact reaction positions before R.Step changes phase.
CAPTURE = """
local R, B, M = require('tlt_rules'), require('tlt_battle'), require('tlt_map')
local T = require('tlt_locale')
T.Configure("en")
local tape = {}
local function sample(s,w)
    local actors, flares = {}, {}
    for i,u in ipairs(s.units) do
        actors[i]={u.uid,u.x,u.z,u.hp,u.attack,u.target or 0,u.frozen,u.aura or 0,u.zone}
    end
    for i,r in ipairs(s.reactions or {}) do flares[i]={r.id,r.uid,r.x,r.z} end
    w.frames[#w.frames+1]={actors,flares}
end
local start, tick = B.Start, B.Tick
B.Start = function(s)
    start(s)
    if s.wave==1 or s.wave==13 or s.wave==20 then
        local w={units={},frames={}}
        tape[tostring(s.wave)]=w
        for i,u in ipairs(s.units) do
            w.units[i]={u.uid,u.kind,u.side,u.lane,u.maxhp,u.element or 0,u.role or "",u.id}
        end
        sample(s,w)
    end
end
B.Tick = function(s)
    local done=tick(s)
    local w=tape[tostring(s.wave)]
    if w then sample(s,w) end
    return done
end
local match = require("simulator").run(17,{})
local land, lanes, kings = {}, {}, {}
for a=-M.HALF,M.HALF do
    for b=-M.HALF,M.HALF do
        if M.Tile(a,b)>0 then land[#land+1]={4*a,4*b,M.Tile(a,b)} end
    end
end
for side=1,2 do
    kings[side]={M.King(side)}
    for lane=1,4 do
        local cells={}
        for i=1,30 do cells[i]={M.Cell(side,lane,i)} end
        lanes[#lanes+1]={cells=cells,spawn={M.Spawn(side,lane)},look={M.Look(side,lane)}}
    end
end
return {match=match,waves=tape,land=land,lanes=lanes,kings=kings}
"""


def capture():
    vm = Source().vm()
    data = native(vm.execute(CAPTURE))
    m = data["match"]
    assert (m["first"], m["second"], m["winner"], m["reason"]) == (78, 87, 1, "leaks")
    assert m["waves"][12]["leaks"] == 66 and m["waves"][19]["lanes"][0]["support"] == 13
    assert m["waves"][0]["lanes"][0]["board"] == [[3, 2, 1], [4, 5, 1], [15, 8, 1]]
    assert m["waves"][0]["lanes"][0]["offer"] == [5, 8, 3]
    for wave, track in data["waves"].items():
        assert len(track["frames"]) == m["waves"][int(wave)-1]["steps"]+1
    TRACE.parent.mkdir(parents=True, exist_ok=True)
    with gzip.open(TRACE, "wt", encoding="utf8") as out:
        json.dump(data, out, separators=(",", ":"))
    return data


if __name__ == "__main__":
    d = capture()
    for wave, track in d["waves"].items():
        print(wave, len(track["units"]), len(track["frames"]), "samples")
