# Prince Snary overworld walk sheet (v3)

`assets/sprites/companion/prince_snary_overworld.png` — 192x192, 4x4 cells of 48px (the party's cell), rows down / left / right / up.

Made in three steps, none of which is a re-roll of the others:

1. `gen_raw.py OUT_STEM` — one paid `images.edit` (gpt-image-2.6-sunburst, 1536x1536, high) anchored on his portrait + battle frames
   and the fighter's walk sheet as the format reference. Needs `OPENAI_API_KEY`. Output is non-deterministic; the raw is not committed.
2. `assemble.py RAW OUT_STEM 39 32` — cut the 16 cells, one global scale (figure ~39px tall; the party's fighter is 44), area downsample,
   one global 32-colour Lab k-means palette snapped from the raw's own fills, darkest colour = the outline.
3. `finalize.py OUT_STEM.canvas.npy OUT.png` — drop specks and orphan pixels, force a 1px selective outline (a dark tint of the fill, near-black on the head) on every silhouette edge,
   register every frame of a row to the same head x and feet on y=46 (no jitter), stand frame 3 := frame 1, right row := mirror of left.

`CompanionFollower` reads the cell from the texture (`cell_of`), foot-aligns a 48px frame like `OverworldPlayer`, and in Mode 7 draws him as an overlay
sprite at the player's scale (the world sprite is a speck behind the trees there).
`tools/snary_walk_shots.sh --map=village|cave|overworld` renders him in the live map under Xvfb in all four directions.
