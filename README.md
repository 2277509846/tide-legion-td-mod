# Tide Legion TD

**v2.6.2** · [简体中文](README.zh-CN.md) · [Install](#install-and-choose-a-language) · [First wave](#your-first-wave) · [Elements](#elemental-reactions) · [Troubleshooting](#troubleshooting)

Defend a shared throne on an island in *Don't Starve Together*, solo or with up to three friends. Each side has four lanes. You command one, and AI fills open seats. A match lasts up to **20 waves**, usually **25–35 minutes**. Destroy the enemy throne to win early.

Place guards on a **6 × 5 grid** and watch them fight automatically. Survivors rush to cover the other lanes at the throne. Between waves, spend wood to send reinforcements against your rivals or strengthen your own throne. Each commander gets a fresh choice of three buffs every wave.

<!-- repo:start -->
![A tactical animation of a simulated match on Tide Island](media/tactical-preview.png)

*Still from the [tactical animation](tools/trailer/README.md) based on the mod's combat simulation. The game uses native Don't Starve Together models and effects.*

[Build from source](#build-from-source) · [Contribute](CONTRIBUTING.md) · [Balance testing](#test-a-balance-change)
<!-- repo:end -->

## Install and choose a language

1. The host and every player need the same version. Extract the mod package into the game's `mods` folder. Check that `mods/tide_legion_td/modinfo.lua` exists and leave `anim/tlt_elements.zip` zipped. Restart the game.
2. The host enables **Tide Legion TD · 潮汐军团** under Server Mods. Create a Survival world with the default surface and ocean. Caves are optional. Worlds that already have Tide Island can continue. Other worlds need a new map.
3. **Server Language** defaults to **English**. The host can select **简体中文** in the world's mod settings. To override this on your screen, open the mod's local settings, change **Personal Language** from **Follow Server** to **English** or **简体中文**, then rejoin.

For a dedicated server, enable the mod on the surface shard. To set a Chinese room default, add `language = "zh"` to the mod's `configuration_options` in `modoverrides.lua`. Each player can still choose their own language.

## Your first wave

1. Find the glowing blue **Tide Gate** near the Florid Postern at spawn. Right-click it and choose **Enter Tide Island**. Enter alive, on foot and in human form. Put down heavy items and clear your cursor first.
2. The first four arrivals get seats. Choose **Ready up** to start, or **Spectate** to watch. The match starts when all seated players are ready.
3. Right-click your **Barracks**, pick a model along the bottom and left-click an empty tile on your **6 × 5** grid. Place a front-line guard toward the island center and a ranged guard closer to your throne. Keep clicking to recruit more of the same type. Right-click the ground to stop.
4. Pick a free buff below your resources. Spend your starting 20 wood at the **Outpost** to send a **Tide Scout** and raise your income by 2 gold per wave.
5. Click **Ready** to lock in. You get 60 seconds for the first build phase and 40 seconds thereafter. Combat starts automatically when time runs out or all online commanders are ready. Click **Unready** to make changes while there's still time.

## Choose a buff each wave

Opposing lanes get the same three distinct choices, always including offense and defense. Hover over the top-left icons for details. Click one to select it, then click it again to reopen the choices. If you skip the pick, **Ready** or the timer selects a defense buff for you.

- **Offense** (sword) strengthens the wave units and boss attacking the enemy lane opposite yours, plus your reinforcements to **any** lane. This includes troops sent before you picked.
- **Defense** (helmet) strengthens your guards, including survivors who move to defend the throne. The throne itself never receives a buff.

Picks stay private during deployment. Once combat starts, hover over the icons in **Standings** to inspect all eight picks. Every buff expires at the end of the wave.

| Offense | Effect | Defense | Effect |
| --- | --- | --- | --- |
| Fury | +12% damage | Valor | +12% damage |
| Rapid Assault | +12% attack speed | Swiftness | +12% attack speed |
| Colossus | +12% starting and maximum HP | Bulwark | 10% less damage taken |
| Onslaught | +15% movement speed | Aegis | Start with a shield worth 15% of max HP |
| Execution | +30% damage against targets below 40% HP | Tidal Renewal | Heal 3% of max HP every 5 seconds |
| Elemental Surge | +30% bonus reaction damage and 25% longer freeze and chill | Resonance | Same effect for your guards |

## Build your lane

Each lane starts with **250 gold, 20 wood, 40 gold per wave and one lumberjack**. Kills pay extra. Right-click your own buildings from nearby during deployment. Hover over a model or icon for details.

| Building | Orders and costs |
| --- | --- |
| Barracks | Draw 6 guard types from a pool of 12. Every hand includes a front-line unit, a ranged attacker and at least 3 elements. |
| Lumber Camp | Hire up to 10 workers for 50 gold each. Each produces 20 wood per wave. Tools add 4 wood per worker per level. Five levels cost 80, 100, 120, 140 and 160 gold. |
| Outpost | Send one of 6 reinforcements to the opposite lane or choose another target. Every 20 wood spent here adds 2 gold per wave. Your team shares a cap of **12 reinforcements per target lane per wave**. |
| Throne Altar | Upgrade your team's Max HP, Attack or Heal per wave. Each has 5 levels costing 60, 100, 140, 180 and 220 wood. Throne HP carries over between waves. |

Empty tiles have pale blue borders and occupied tiles have gold borders. Green previews mark valid placements. Red means the tile is invalid or you need more gold.

**Click a deployed guard** to manage it. Use the cane to move or swap guards, the yellow staff to upgrade or the hammer to sell immediately for 80% of your investment. Level 2 costs the original price and level 3 costs twice that. Guards return to their tiles at full health each wave.

**Reroll** replaces at least three options. You get five rerolls per match, the first free and the next four at 20 gold each. Deployed guards keep their positions and levels. You can still move, upgrade or sell them after their cards leave your hand.

## Read the battlefield

Your commander is invincible. Combat is automatic. Use **WASD** to move, **Q/E** to rotate and the wheel to zoom. Click a lane number or crown on the lower-right map to teleport. Click the lower-left stone to return to your Barracks. You stay where you are between waves.

The **Standings** panel at the top right shows names, lumberjacks, tool levels, gold income and wood production. The skull counts surviving enemies, including bosses and reinforcements. Leaks count against their original lane until killed. Collapse the panel with **−** to keep just the team totals.

Hover over the enemy model at the top for troop counts, stats, elements and the next wave. About two thirds of regular enemies fight in melee and one third attack from range. Bosses arrive on waves **5, 10, 15 and 20**. Pierce deals 25% extra damage to Light armor, Magic to Heavy and Normal to Arcane.

### Elemental reactions

<!-- repo:start -->
![Water, Fire, Ice and Storm icons at several display sizes](art/elements/preview.png)
<!-- repo:end -->

Each wave splits two elements as evenly as possible across its regular troops and boss. Every lane gets the same lineup. All six pairs appear once per six waves. Reinforcements keep their own elements.

The symbol under a unit shows its attack element. The icon beside its health bar shows a temporary aura. Each unblocked primary hit applies an aura for 4 seconds. Matching hits refresh it. A different element triggers a reaction and clears the aura. Splash damage adds no aura. Thrones are immune to elemental reactions.

| Reaction | Elements | Effect |
| --- | --- | --- |
| Vaporize | Fire → Water | Second hit deals 2× damage, or 1.5× in reverse |
| Melt | Ice → Fire | Second hit deals 2× damage, or 1.5× in reverse |
| Freeze | Water + Ice | Stops actions for 1.2 seconds, followed by 2 seconds of freeze immunity. Bosses instead move and attack 40% slower for 2 seconds. |
| Overload | Fire + Storm | Deals 80% of attack as extra damage to the target and nearby enemies. |
| Shock | Water + Storm | Hits the target and up to two nearby enemies twice for 35% of attack each, 1 second apart. |
| Superconduct | Ice + Storm | Deals 40% of attack in an area and increases Normal and Pierce damage taken by 20% for 4 seconds. |

## Join late, reconnect or load a save

- AI commanders build at the start of deployment. They send troops, upgrade the throne and pick buffs just before combat. They favor defense after a leak or when their throne is below 85% HP.
- To take over an AI lane as a spectator, click an allied lane with a **gold marker** on the map during deployment, then click **Claim lane** above the map. You inherit its guards, hand, rerolls, resources, income and stats. You can pick your own buff.
- A **gray marker** means the seat belongs to an absent player. AI covers for them and keeps their chosen buff. Return through the gate to resume command. If every human commander leaves, the match pauses and requests a save. One of them must return before spectators can claim AI lanes.
- A save made during combat restarts that wave with its locked formations, reinforcements and picks. Older saves keep their lane count and progress. If an older wave was already locked or a queued reinforcement has no known sender, both sides play that wave without buffs. Choices resume next wave.

## Win or leave

Surviving guards rush to the throne when their lane is clear. Enemies that break through count as leaks. After 120 seconds, each remaining enemy counts as a leak and deals three times its base attack to your throne.

The first team to lose its throne loses the match. If both stand after wave 20, the higher remaining HP percentage wins. Fewer total leaks break a tie. An exact tie or simultaneous destruction ends in a draw.

Choose **Play again** to regroup. Admins can end a match early by clicking **Admin reset** twice within four seconds.

Click the paddle to **Leave island** at any time. You keep your character and gear. Island resources and upgrades stay in the match. Ordinary survival drains pause on the island, but world time, seasons and food spoilage continue. Before disabling the mod, have everyone leave the island and save the world.

## Troubleshooting

| Symptom | What to try |
| --- | --- |
| The mod is missing from Server Mods | Check the folder depth. A second `tide_legion_td` directory inside the first prevents discovery. Restart the game after installing. |
| No Tide Gate at spawn | Check the surface near the Florid Postern. The island needs ocean and is placed during world generation. Keep your old save and create a new world if the map has no island. |
| I cannot place a guard | Click **Unready**, return to your lane, open your Barracks and check your gold. A spectator first needs to claim a gold-marked lane during deployment. |
| A match is paused while I spectate | An original commander must return through the gate. That unlocks AI seats for spectators during deployment. |
| Controls or menus overlap | Try a fresh world with just this mod enabled. Use a keyboard and mouse. Other camera, input and HUD mods can change how controls work. |

<!-- repo:start -->
## Build from source

From the repository root, run the following command with Python 3.10 or later. Packaging uses the standard library and the bundled element icons. It leaves the installed game untouched.

```shell
python -B -X utf8 tests/install.py --package-only
```

Extract `dist/tide_legion_td-2.6.2-public.zip` as described [above](#install-and-choose-a-language). You can also copy the entire `tide_legion_td` folder from a checkout into `mods`.

## Test a balance change

Install the [development dependencies](CONTRIBUTING.md#development-setup) and run the simulator from the repository root.

```shell
python -B -X utf8 tests/balance.py --preset quick --open
```

The simulator compares 36 seeded AI matches against the frozen 2.6.0 package. Its local report includes wave-by-wave leaks, throne health, economy and a formation replay. On Windows, double-click `启动平衡测试.bat` for the interactive menu. The menu and report are in Simplified Chinese.

See the [balance lab guide](tests/balancer/README.md) for experiments or [CONTRIBUTING.md](CONTRIBUTING.md) for code review, localization, testing and release checks.
<!-- repo:end -->

## License and credits

Tide Legion TD is an independent, unofficial fan project. The [MIT License](LICENSE) covers the project's original code, documentation and element icons. *Don't Starve Together*, its trademarks and game assets belong to Klei Entertainment and their respective owners. The mod references models, effects and item icons from your installed game. Klei's assets are outside the project license.

[Don't Starve Together on Steam](https://store.steampowered.com/app/322330/) · [Klei's modding guidance](https://support.klei.com/hc/en-us/articles/360029555992-Modding-Don-t-Starve-and-Don-t-Starve-Together) · [Player Creation Guidelines](https://support.klei.com/hc/en-us/articles/360029880791-Player-Creation-Guidelines)
