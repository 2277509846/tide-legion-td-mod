"""Run with python -B -X utf8 tests/test_balance.py [-v]. No DST install needed."""
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import balance
from balancer import alerts, analysis, jobs, run, report
from balancer.engine import ART, DEFAULT, HERE, ROOT, LuaRuntime, Source, baseline_path


class Regression(unittest.TestCase):
    def test_lua_observer(self):
        start=Path.cwd()
        try:
            os.chdir(ROOT)
            LuaRuntime().execute("dofile('tests/balancer/test_observer.lua')")
        finally:
            os.chdir(start)

    def test_histories(self):
        for archive in sorted(ART.glob("v*/tide_legion_td.zip")):
            with self.subTest(archive=archive):
                src=Source(archive)
                self.assertTrue(src.catalog["creep"])
                # Check the two historical API shapes without requiring
                # telemetry from an archive that predates it.
                if src.version not in ("2.2.0","2.5.0"):
                    continue
                result=src.trial(1,replay=True)
                self.assertNotIn("stats",result)
                self.assertEqual(len(result["waves"][0]["lanes"]),8)
                self.assertEqual(len(result["waves"][0]["lanes"][0]["incoming"][0]),3)

    def test_matched_variants(self):
        src=Source()
        original=src.trial(1,observe=False)
        observed=src.trial(1,observe=True,suite="units",replay=True)
        self.assertTrue(observed.pop("stats")["units"])
        removals=observed["removals"]
        self.assertTrue(all(x["cost"]>0 for x in removals))
        self.assertEqual(len({(x["kind"],x["id"]) for x in removals}),len(removals))
        self.assertEqual({r["kind"] for r in removals},{"guard","send"})
        observed["removals"]=[]
        self.assertEqual(original,observed)
        cards=src.trial(1,suite="buffs",observe=False)
        for row in cards["cards"]:
            offered=original["waves"][row["wave"]-1]["lanes"][(row["side"]-1)*4+row["lane"]-1]
            self.assertEqual([c["id"] for c in row["cards"]],offered["offer"])
            picked=next(c for c in row["cards"] if c["id"]==offered["buff"])
            self.assertEqual(picked["steps"],original["waves"][row["wave"]-1]["steps"])
        cards["cards"]=[]
        self.assertEqual(original,cards)

    def test_pipeline(self):
        with tempfile.TemporaryDirectory() as folder:
            state=Path(folder)
            with patch.object(run,"STATE",state), patch.object(run,"REPORTS",state/"test"):
                self.assertEqual(balance.main(["--seed","1","--baseline",DEFAULT,"--strict"]),0)
                path=Path((state/"last").read_text(encoding="utf8"))
                data=run.load_json(path/"results.json")
                self.assertTrue((path/"index.html").exists())
                self.assertTrue((path/"replays/0/1.html").exists())
                self.assertEqual(len(data["datasets"]),2)
                self.assertIn("0/1",data["replays"])
                self.assertTrue(all(a["级别"]=="样本不足" for a in data["datasets"][0]["alerts"]))
                self.assertEqual(len(data["datasets"][0]["tables"]["守军"])>=12,True)
                with patch.object(Source,"trial",side_effect=AssertionError("unexpected new simulation")):
                    self.assertEqual(balance.main(["--resume"]),0)
                    # Removing one result must recover it from the baseline cache.
                    (path/"raw/baseline/1.json.gz").unlink()
                    self.assertEqual(balance.main(["--resume"]),0)
                self.assertEqual(data["datasets"],run.load_json(path/"results.json")["datasets"])
                data["title"]="</script><script>console.log('no')</script>"
                report.write(path/"test.html",data)
                self.assertNotIn(data["title"],(path/"test.html").read_text(encoding="utf8"))
                with self.assertRaises(ValueError):
                    jobs.read(path/"raw/0/1.json.gz","wrong",1)

    def test_paired_alerts(self):
        config=alerts.check_targets(run.load_json(HERE/"targets.json"))
        def sample(i,broken):
            return {"seed":i,"wave":1,"winner":0,"ticks":300,"prep":60,"first":0,"second":0,
                    "waves":[{"steps":300,"timeout":False,"broken":broken,"teams":[{"hurt":0}]*2,
                              "eco":{"income":42,"invest":180}}]}
        a=[sample(i,8) for i in range(1,41)]
        b=[sample(i,1) for i in range(2,42)]
        ds={"tables":{}}
        self.assertTrue(alerts.assess(ds,a,b,"对照",config,last=1))
        change=next(r for r in ds["tables"]["版本差异"] if r["指标"]=="漏线率")
        self.assertEqual((change["配对种子"],change["差值"]),(39,87.5))
        self.assertTrue(any(r["波次"]==1 and r["级别"]=="警告" for r in ds["alerts"]))
        self.assertEqual(alerts.interval([1,2,3],[1,2,3],"median"),(0,0))


if __name__=="__main__":
    unittest.main()
