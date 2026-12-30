"""Offline surface shard integration test. Uses the installed copy, never a player save."""
from pathlib import Path
import os
import re
import shutil
import subprocess
import sys
import time
from install import ROOT, GAME, verify_runtime

verify_runtime()

BASE = ROOT / ".test_dst"
BIN = GAME / 'bin64'
EXE = BIN / "dontstarve_dedicated_server_nullrenderer_x64.exe"
CLUSTER = "Tide" + str(time.time_ns())
folder = BASE / 'TLT' / CLUSTER
master = folder / 'Master'
master.mkdir(parents=True, exist_ok=True)
(folder / "cluster.ini").write_text("""[GAMEPLAY]
game_mode = survival
max_players = 6
pause_when_empty = false
pvp = false
[NETWORK]
cluster_name = Tide Legion QA
offline_cluster = true
lan_only_cluster = true
cluster_password = localtest
cluster_intention = cooperative
[MISC]
console_enabled = true
[SHARD]
shard_enabled = false
""")
(master / "server.ini").write_text("""[NETWORK]
server_port = 11008
bind_ip = 127.0.0.1
[ACCOUNT]
encode_user_path = true
[STEAM]
master_server_port = 27223
authentication_port = 8856
""")
language = "zh" if "--zh" in sys.argv else "en"
options = 'language="zh"' if language == "zh" else ""
(master / 'modoverrides.lua').write_text('return { ["tide_legion_td"] = {enabled=true, configuration_options={' + options + '}} }\n')


def run(stage, expected_draws=2):
    path = folder / (stage + ".log")
    print(f"{stage} log {path}", flush=True)
    with path.open("wb") as log:
        p = subprocess.Popen([str(EXE), "-persistent_storage_root", str(BASE), "-conf_dir", "TLT",
                              "-cluster", CLUSTER, "-shard", "Master", "-offline",
                              "-skip_update_server_mods", "-ugc_directory", str(BASE / "ugc")],
                             cwd=BIN, creationflags=subprocess.CREATE_NO_WINDOW, stdin=subprocess.PIPE,
                             stdout=log, stderr=subprocess.STDOUT)

        def execute(command):
            p.stdin.write((command + '\n').encode('utf8'))
            p.stdin.flush()

        end = time.monotonic() + 175
        ready = passed = False
        try:
            while p.poll() is None and time.monotonic() < end:
                content = path.read_text(encoding='utf8', errors='replace')
                content = "\n".join(line for line in content.splitlines() if "RemoteCommandInput:" not in line)
                if any(s in content for s in ("LUA ERROR", "assertion failed!", "Error running", "TLT TEST FAILED",
                                              "Could not find anim [", "MOD ERROR", "LUA stack traceback",
                                              "Failed to start server")):
                    break
                if not ready and "[Tide Legion] Island ready" in content:
                    ready = True
                    print(next(line for line in content.splitlines() if "Island ready" in line), flush=True)
                    if stage == "boot":
                        execute("print('TLT PASS boot',TheWorld.components.tlt_game.gate.prefab)")
                    else:
                        blocks = [block for name in ("terrain", stage) for block in
                                  (ROOT / "tests" / (name + ".lua")).read_text(encoding="utf8").split("\n\n")]
                        for block in blocks:
                            code = " ".join(line.strip() for line in block.splitlines()
                                            if line.strip() and not line.lstrip().startswith("--"))
                            if code:
                                code = f'local expectedLanguage="{language}" local expectLegacy={str(bool(fixture)).lower()} ' + code
                                if stage == "restore":
                                    code = f"local expectedDraws={expected_draws} " + code
                                execute("do local ok,err=pcall(function() " + code + " end) if not ok then print('TLT TEST FAILED',err) end end")
                if re.search(r"\]: TLT PASS "+stage,content):
                    passed = True
                    print(*[line for line in content.splitlines() if "TLT QA" in line or "TLT PASS" in line],sep="\n")
                    break
                if "Tide Legion]" in content and not ready and "Sim paused" in content:
                    break
                time.sleep(.4)
        finally:
            if p.poll() is None:
                execute("c_shutdown(false)")
                try:
                    p.wait(25)
                except subprocess.TimeoutExpired:
                    p.terminate()
                    p.wait(8)
        if not passed or p.returncode:
            print("\n".join(line for line in path.read_text(encoding="utf8",errors="replace").splitlines()
                            if "RemoteCommandInput:" not in line)[-3100:])
            raise SystemExit(f"Failed {stage} ({p.returncode})")


fixtures = {"--legacy": ("v1", 0), "--legacy-201": ("v201", 1), "--legacy-221": ("v221", 2),
            "--legacy-230": ("v230", 2), "--legacy-240": ("v240", 2), "--legacy-250": ("v250", 2)}
fixture = next((fixtures[key] for key in sys.argv if key in fixtures), None)
if fixture:
    # Replay a copy of the pre-upgrade paused match. The original fixture
    # and user saves are never opened by the running server.
    version, draws = fixture
    shutil.copytree(BASE / (version + "_fixture"), master / 'save')
    run("restore", expected_draws=draws)
elif "--boot" in sys.argv:
    run("boot")
else:
    run("native")
    run("restore")
    def plan(stage):
        lines = (folder / (stage + ".log")).read_text(encoding="utf8", errors="replace")
        return re.search(r"TLT QA wave plan\s+([1-4/]+)", lines).group(1)
    assert plan("native") == plan("restore") and plan("restore").count("/") == 19
    def buffs(stage):
        lines = (folder / (stage + ".log")).read_text(encoding="utf8", errors="replace")
        return re.search(r"TLT QA saved buffs\s+([0-9/,-]+)", lines).group(1)
    assert buffs("native") == buffs("restore") and buffs("native").count("/") == 3
    print("Verified all four offers and eight locked buffs across a server restart.")
    print("Verified the saved 20-wave element sequence after a complete server restart.")
