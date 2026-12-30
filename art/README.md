# Tide Legion TD artwork

![Water drop, flame, snow crystal and lightning icons at game size](elements/preview.png)

The four original [element icons](elements/) use a 96 × 96 SVG canvas. Each icon appears on cards, below the unit and beside a health bar during a temporary elemental aura. The bottom rows in the preview show how the outlines read at 28 and 18 pixels.

The game supplies the unit models. The mod ships one animation bank for the four icons. To update it, install the [development dependencies](../CONTRIBUTING.md#development-setup), edit the SVG files and run these commands from the repository root.

```shell
python -B -X utf8 tools/element_icons.py
python -B -X utf8 tests/test_dst_anim.py
```

Review `art/elements/preview.png` at native size and include it with the SVG changes and `tide_legion_td/anim/tlt_elements.zip`. Keep the bank zipped. With a local game install, run `python -B -X utf8 tests/check.py` to check its use in both languages.

The versioned packages in this directory are frozen inputs for [balance comparisons](../tests/balancer/README.md). The default benchmark uses 2.6.0. The extended regression check uses 2.5.0. Build new packages in `dist/` to keep these reference files intact.
