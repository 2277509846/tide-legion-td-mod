"""Run with python -B -X utf8 tests/balancer/test_scenarios.py from any folder."""
from contextlib import redirect_stdout
from io import StringIO
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch
import sys
import unittest

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.path[:0] = [str(HERE), str(ROOT / ".test_tools")]
from lupa.lua51 import LuaRuntime
import scenarios


def vm():
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.globals().package.path = ";".join(
        [(HERE / "?.lua").as_posix(), (ROOT / "tide_legion_td/scripts/?.lua").as_posix()])
    lua.execute('require("tlt_locale").Configure("zh")')
    return lua


class Scenarios(unittest.TestCase):
    def test_isolation(self):
        lua = vm()
        example = scenarios.load(HERE / "wave13.json")
        self.assertEqual(len(example), 2)
        rows = scenarios.apply(lua, example[0]["changes"])
        self.assertEqual((rows[0]["before"], rows[0]["after"]), (20, 19))
        probe = """
            local d = require("tlt_defs")
            local w = d.waves[13]
            return d.Formation(w).melee.damage, d.Formation(w).ranged.damage, w.damage
        """
        self.assertEqual(lua.execute(probe), (19, 19, 26))
        self.assertEqual(vm().execute(probe), (20, 20, 26))

    def test_overrides(self):
        lua = vm()
        rows = scenarios.apply(lua, {
            "wave.5.boss.hp": 1700, "wave.5.melee.damage": 15, "guard.2.cost": 35,
            "guard.1.interval": 1.4, "send.4.cost": 60, "send.1.cost": 30, "send.1.income": 1,
            "buff.6.control": 50, "reaction.freeze": 23, "king.hp": 1200, "king.heal": 25,
            "economy.gold": 400, "economy.woodStep": 8, "economy.techCost": 40,
        })
        self.assertEqual(sum(row["key"] == "send.4.income" and row["after"] == 6 for row in rows), 1)
        lua.execute("""
            local d = require("tlt_defs")
            local wave = d.Formation(d.waves[5])
            assert(wave.boss.hp==1700 and wave.melee.damage==15 and wave.ranged.damage==8)
            assert(d.UpgradeCost(2,2)==70 and d.units[1].interval==1.4)
            assert(d.sends[4].income==6 and d.sends[1].income==1)
            assert(require("tlt_buffs").defs[6].control==50)
            assert(require("tlt_elements").tuning.freeze==23)
            local s = require("tlt_rules").New(4, 1)
            assert(s.teams[2].king.hp==4800 and s.teams[1].lanes[4].gold==400)
            assert(select(3, d.KingStats(4,1,{0,0,2}))==200)
            assert(d.Wood(2,3)==88 and d.TechCost(1)==60 and d.TechCost(d.MaxTech)==nil)
        """)

    def test_invalid_never_partial(self):
        lua = vm()
        for bad in [{"notAField": 0}, {"wave.1.boss.hp": 10}, {"send.1.cost": 23},
                    {"reaction.freeze": 2.5}, {"reaction.chill": 0}, {"buff.11.period": 0},
                    {"wave.1.normal.hp": 20, "wave.1.ranged.hp": 5}, {"king.hp": True},
                    {"economy.gold": float("inf")}, {"guard.1.interval": .01}]:
            with self.assertRaises(ValueError):
                scenarios.apply(lua, {"guard.1.cost": 10, **bad})
        self.assertEqual(lua.eval('require("tlt_defs").units[1].cost'), 50)

    def test_editor(self):
        with TemporaryDirectory() as folder, redirect_stdout(StringIO()):
            with patch("builtins.input", side_effect=["1", "试验", "1", "1", "13", "2", "19",
                                                       "3", "1"]):
                path = scenarios.edit(Path(folder), vm())
            self.assertEqual(scenarios.load(path), [{"name": "试验", "changes": {"wave.13.normal.damage": 19}}])
            with patch("builtins.input", side_effect=["3", "1"]):
                self.assertEqual(path, scenarios.edit(Path(folder), vm()))

    def test_strategy_commands(self):
        for name in ("economy", "defense", "burst", "king", "send", "attackbuff", "defensebuff"):
            for side, lane in [(1, 3), (2, 0)]:
                lua = vm()
                lua.globals().strategy, lua.globals().side, lua.globals().lane = name, side, lane
                lua.execute("""
                    local R, D = require("tlt_rules"), require("tlt_defs")
                    require("strategies").install(strategy,side,lane)
                    local s=R.New(4, 7)
                    for _,team in ipairs(s.teams) do
                        for _,x in ipairs(team.lanes) do x.wood=3000 end
                    end
                    R.OpenBuild(s, {{ai=true},{ai=true},{ai=true},{ai=true}})
                    R.Step(s,.1,{true,true,true,true})
                    for t,team in ipairs(s.checkpoint.teams) do
                        for i,x in ipairs(team.lanes) do
                            assert(x.ready and x.gold>=0 and x.wood>=0 and #x.incoming<=D.MaxSends)
                            if t==side and (lane==0 or i==lane) then
                                if strategy=="economy" then assert(x.tech==1 and x.workers==2)
                                elseif strategy=="defense" then assert(x.bought)
                                elseif strategy=="burst" then assert(x.sent==0)
                                elseif strategy=="send" then assert(x.sent>0)
                                elseif strategy=="king" then assert(team.king.levels[1]>0)
                                else assert(require("tlt_buffs").defs[x.buff].offense==(strategy=="attackbuff")) end
                            else
                                assert(x.tech==0 and x.workers==1)
                            end
                        end
                    end
                """)


if __name__ == "__main__":
    unittest.main()
