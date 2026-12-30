# Make the tactical trailer

The English film follows a simulated match with seed 17. The player-facing trailer and its [upload copy](youtube.md) identify the scenes as a tactical simulation. The animation uses original map symbols, a vector crest and the mod's element icons. It contains no captured game footage, player data or game assets.

## Rebuild from a clean checkout

Install the [development dependencies](../../CONTRIBUTING.md#development-setup) and run these commands from the repository root. The renderer uses Impact, Georgia Bold, Arial Bold and Consolas Bold where available. On Linux, install the DejaVu Sans Condensed Bold, Serif Bold, Sans Bold and Sans Mono Bold fonts.

```shell
python -B -X utf8 tools/trailer/render.py --stills
python -B -X utf8 tools/trailer/render.py --silent
```

The first command refreshes `media/tactical-preview.png` and writes the thumbnail, English SRT and upload copy to `dist/youtube/`. The second one also encodes an 85-second silent MP4 at 1920 × 1080, 30 fps. Use `--workers 1` to reduce memory use. The renderer uses FFmpeg through imageio-ffmpeg and requires an H.264 encoder.

## Match data and editing

`capture.py` runs the current Lua rules in a temporary VM. It records the island geometry, positions, HP, targets and reactions every 100 ms for waves 1, 13 and 20. It also checks the first formation, card offer and final tiebreaker. The resulting local trace is stored at `.local/video/17.json.gz`. Use `--reuse` when editing only graphics or timing. Recapture after any rules change.

`battle.py` interpolates positions and draws the actors. `scenes.py` selects time ranges, including slow motion for Freeze, Melt and Overload. Placement and card selection are illustrative reconstructions from the first lane's recorded board and pick. When updating the story, verify all unit IDs, reaction frames, names, counts, HP and cues against the new trace. Update the captions and chapter times together.

## Optional local soundtrack

The release uses original music and effects generated with Sound. Audio inputs and finished videos stay outside Git. To make a new scored cut, supply your own cleared stereo WAVs in 48 kHz, 16-bit PCM.

```shell
python -B -X utf8 tools/trailer/render.py --score score.wav --effects effects.wav --burst burst.wav
```

The default files under `.local/audio/` are `tidescore.wav`, `tidefx.wav` and `tideburst.wav`. Allow 85 seconds for the score, 12 seconds for the effects reel and at least 3 seconds for the crystal impact. In `mix.py`, the reel contains a swell at 0.24 s, a placement click at 1.97 s, a metal hit at 5.92 s and a coin chime at 9.84 s. Adjust those cuts to your own recording. The final file is `dist/youtube/Tide-Legion-TD.mp4` with AAC stereo. Review the mix and subtitles before uploading. The scripts do not publish anything.
