# Make the Tide Legion TD trailers

## Gameplay edition

The gameplay trailer combines 44 seconds of in-game shots with titles and tactical diagrams. The shots were staged in a local Don't Starve Together session with the mod enabled. The battle cameras follow a replay of seed 17. The diagrams use the same seed and the simulated match supplies the final score. The English [captions](gameplay/trailer.en.srt) follow this cut.

Keep the three original window-only recordings outside Git. The edit expects 16:9 H.264 reels at 30 fps, with the original pre-roll. It reads video only and uses the separate soundtrack below. The capture has no desktop, cursor or game audio. No game recordings or audio files are included in the repository.

| Local source | Shots used |
| --- | --- |
| `.local/shoot/reelA.mp4` | Portal, guard purchases, first fight, outpost, final wave and allied support |
| `.local/shoot/reelB.mp4` | Leaks, king, first charge, boss close-up and thumbnail |
| `.local/shoot/reelC.mp4` | AI formations during preparation |

With the local reels and audio in place, run the following from the project root.

```shell
python -B -X utf8 tools/trailer/render.py --gameplay .local/shoot
```

The renderer writes `Tide-Legion-TD-Gameplay.mp4`, `thumbnail.jpg` and `trailer.en.srt` to `dist/trailers/gameplay/`. Use `--silent` to skip the audio inputs or `--stills` to generate just the cover and captions.

For a fresh capture, edit the source frame offsets in `gameplay.py` and check the HUD positions, purchase highlights and cover frame. Use a temporary local profile and keep names and menus out of the recording. Match the game's language to the captions. Verify the selected wave and timing before using the same tactical data.

## Steam Workshop previews

Use the local `reelA.mp4` recording above to make the gallery clips and the square cover. The scripts use frame positions from the original 1728 × 972 capture. Adjust the crops and timing if you use new footage.

```shell
python -B -X utf8 tools/trailer/workshop.py
python -B -X utf8 tools/trailer/workshop_cover.py
```

Check the three looping GIFs in `dist/workshop/gameplay/` and the cover in `dist/workshop/preview.gif`. Each file must stay below 1 MB. These previews are separate from the in-game mod icon.

## Tactical edition

The tactical trailer and its [English captions](trailer.en.srt) follow a simulated match with seed 17. The animation uses original map symbols, a vector crest and the mod's element icons. It contains no captured game footage, player data or game assets.

### Rebuild the tactical edition from a clean checkout

Install the [development dependencies](../../CONTRIBUTING.md#development-setup) and run these commands from the repository root. The renderer uses Impact, Georgia Bold, Arial Bold and Consolas Bold where available. On Linux, install the DejaVu Sans Condensed Bold, Serif Bold, Sans Bold and Sans Mono Bold fonts.

```shell
python -B -X utf8 tools/trailer/render.py --stills
python -B -X utf8 tools/trailer/render.py --silent
```

The first command refreshes `media/tactical-preview.png` and writes the thumbnail and English captions to `dist/trailers/`. The second one also encodes an 85-second silent MP4 at 1920 × 1080, 30 fps. Use `--workers 1` to reduce memory use. The renderer uses FFmpeg through imageio-ffmpeg and requires an H.264 encoder.

## Match data and editing

`capture.py` runs the current Lua rules in a temporary VM. It records the island geometry, positions, HP, targets and reactions every 100 ms for waves 1, 13 and 20. It also checks the first formation, card offer and final tiebreaker. The resulting local trace is stored at `.local/video/17.json.gz`. Use `--reuse` when editing only graphics or timing. Recapture after any rules change.

`battle.py` interpolates positions and draws the actors. `scenes.py` selects time ranges, including slow motion for Freeze, Melt and Overload. Placement and card selection are illustrative reconstructions from the first lane's recorded board and pick. When updating the story, verify all unit IDs, reaction frames, names, counts, HP and cues against the new trace. Update the captions and chapter times together.

## Optional local soundtrack

The release uses original music and effects generated with Sound. Audio inputs and finished videos stay outside Git. To make a new scored cut, supply your own cleared stereo WAVs in 48 kHz, 16-bit PCM.

```shell
python -B -X utf8 tools/trailer/render.py --score score.wav --effects effects.wav --burst burst.wav
```

The default files under `.local/audio/` are `tidescore.wav`, `tidefx.wav` and `tideburst.wav`. Allow 85 seconds for the score, 12 seconds for the effects reel and at least 3 seconds for the crystal impact. In `mix.py`, the reel contains a swell at 0.24 s, a placement click at 1.97 s, a metal hit at 5.92 s and a coin chime at 9.84 s. Adjust those cuts to your own recording. The renderer encodes the final mix as AAC stereo.
