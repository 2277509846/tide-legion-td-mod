# Contributing to Tide Legion TD

Small fixes, translations, tests, artwork and gameplay experiments are welcome. If you are new to the mod, play through [the first wave](README.md#your-first-wave) to see how commands, deployment and automatic combat fit together.

## Report a problem

Describe what you expected, what happened and the shortest steps that reproduce it. Include the mod and game versions, host or client role, room language, personal language override, wave and active mods. For a simulation, give the seed, benchmark version and command. Paste a short error trace if relevant. Remove account IDs, personal paths, cluster tokens and other private data before sharing logs or screenshots.

## Development setup

Run commands from the repository root. The mod uses Lua 5.1. Python 3.10 or newer runs the checks and offline simulator through Lupa. The development requirements also cover image compilation and the [trailer tools](tools/trailer/).

On Windows with PowerShell and Python 3.11, for example, create an isolated environment and check that the Lua 5.1 binding loads.

```powershell
py -3.11 -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install -r requirements-dev.txt
python -c "from lupa.lua51 import LuaRuntime; print(LuaRuntime().eval('_VERSION'))"
```

On macOS or Linux, use `python3 -m venv .venv` and `source .venv/bin/activate` before the same pip and Python checks. A game installation is optional for the offline suite.

## Make a focused change

Start from `main` and create a branch such as `fix/reconnect-seat` or `feature/wave-preview`. Keep one behavior change per pull request. Use short, imperative commit subjects such as `Preserve the selected lane after reconnecting`. Include relevant tests and update both [English](README.md) and [Simplified Chinese](README.zh-CN.md) instructions when player behavior changes.

| Area | Where to start | What to preserve |
| --- | --- | --- |
| Actions and economy | `tlt_rules.lua`, `tlt_ai.lua`, `components/tlt_game.lua` | The server owns the match. Validate ownership, phase, costs, bounds and shared caps on the server. AI follows the same spending rules. |
| Combat | `tlt_battle.lua`, `tlt_elements.lua`, `tlt_buffs.lua` | Keep each 100 ms step deterministic. Use the match's seeded draws and stable iteration. Keep rendering, observation and wall-clock time out of simulation decisions. |
| Saves and reconnects | `tlt_rules.lua`, `components/tlt_game.lua` | Supply defaults for missing fields. A locked wave must replay without rerolling offers, charging twice or paying rewards twice. Preserve reserved seats. |
| Multiplayer | `modmain.lua`, `tlt_client.lua` | Register RPC handlers in matching order on all peers. Preserve snapshot sequence checks, UTF-8 message handling and rejection of stale commands. Exercise both a local host and a joining player. |
| HUD and languages | `scripts/widgets/`, `tlt_locale.lua`, `tlt_ui_text.lua` | Resolve language per client. Keep localized strings out of protocol keys and save data. Check English and Chinese layout, hover text, resizing and repeated island entry and exit. |

The Lua paths above are relative to `tide_legion_td/` or its `scripts/` folder. Keep shared rules usable in an isolated Lua VM. For element artwork changes, follow the [icon build guide](art/README.md) and include the updated source, preview and compiled bank.

## Choose checks for your change

### Offline checks

```shell
python -B -X utf8 tests/test_install.py -v
python -B -X utf8 tests/test_dst_anim.py -v
python -B -X utf8 tests/test_balance.py -v
python -B -X utf8 tests/balancer/test_scenarios.py -v
python -B -X utf8 tests/install.py --package-only
```

The installer tests use temporary directories. The last command builds the public ZIP in `dist/` and leaves the local game installation untouched. Legacy artwork checks may be skipped when retired source sheets are absent. The animation compiler tests use their own fixtures.

### Balance and replay

For changes to units, waves, income, AI or buffs, compare the same seeds on both revisions. Start with the quick preset, then replay an affected seed.

```shell
python -B -X utf8 tests/balance.py --preset quick --baseline 2.6.0 --start 1
python -B -X utf8 tests/balance.py --seed 17 --baseline 2.6.0 --replay
```

Summarize the baseline, seed range, intended effect and measured changes in the pull request. Report estimated duration, leak rates for affected waves, throne damage and early wins. Identify any unrelated changes. When the parent revision differs from the benchmark, run the same command before and after your patch and include that comparison too.

The [balance guide](tests/balancer/README.md) covers parameter trials, unit removal, buff comparisons, strategy tests and release-size runs. The quick preset uses 36 seeds. Treat small samples as exploratory. Strict mode can fail on existing balance warnings, so compare alerts with the baseline. Keep the frozen 2.5.0 and 2.6.0 test packages intact.

### Checks with Don't Starve Together installed

Set `DST_GAME` to your local game root, the folder that contains `data/databundles/scripts.zip`. The following PowerShell example runs Lua, asset, UI and multiplayer checks against those files.

```powershell
$env:DST_GAME = "C:\Games\Steam\steamapps\common\Don't Starve Together"
python -B -X utf8 tests/check.py
```

For a Windows server integration test, close the game and back up any local changes under `mods/tide_legion_td`. The first command below **updates that directory** with the public build. The other commands use the installed 64-bit dedicated server to create separate offline test worlds under `.test_dst/`. Run them one at a time.

```powershell
python -B -X utf8 tests/install.py
python -B -X utf8 tests/server.py
python -B -X utf8 tests/server.py --zh
```

The optional `--legacy*` server tests require local save fixtures. For a manual multiplayer check, join a fresh ocean world, enter the Tide Gate, deploy a guard, claim an AI lane, disconnect and return. Verify the original seat and resources survive. Check that the ordinary HUD returns when leaving the island.

## Before opening a pull request

- Explain the player-visible effect, the reason for the change, how you tested it and any checks you could not run. For UI changes, include both languages and the tested screen sizes.
- Check the staged diff. Keep private configuration, commercial promotion, credentials, personal identifiers, game saves, generated reports and release ZIPs out of commits. Public builds must work without local overrides.
- Add only work that you have permission to share under the [MIT License](LICENSE). Credit third-party work and link its license when applicable. Reference the installed game's assets by name. Never commit copies of Klei's game files or other protected material. See [Klei's modding guidance](https://support.klei.com/hc/en-us/articles/360029555992-Modding-Don-t-Starve-and-Don-t-Starve-Together).
- For a release, keep the version in `modinfo.lua` and both guides in sync. Check a clean checkout, install the public ZIP, and confirm the original element bank remains zipped inside it. Sections delimited by the `repo:start` and `repo:end` HTML comments are omitted from packaged guides, so keep links to repository-only resources within those sections.
