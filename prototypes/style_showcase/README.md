# Art style showcase

One detailed Jakarta street (shophouses, awnings, shop signs, power lines, parked scooters, a bakso cart, an angkot, people) rendered in six candidate art styles, so the community can compare directions before committing to one.

![Comparison](../../docs/art-styles/comparison.png)

Render a style (needs a real renderer, not `--headless`):

```bash
godot --path . res://prototypes/style_showcase/showcase.tscn -- --style=cel --out=/tmp/cel.png
```

Styles: `realistic`, `cel`, `ps1`, `painterly`, `topdown`, `voxel`.

- **realistic**: standard PBR materials with procedural grime/normal textures, SSAO, SSIL, glow, aerial fog (desktop "High" preset).
- **cel**: hard two-tone light (`toon.gdshader`) plus inverted-hull outlines (`outline.gdshader`).
- **ps1**: vertex snapping, per-vertex lighting, 16 px nearest textures, distance fog, 320x180 render with Bayer dithering.
- **painterly**: soft irregular light falloff and colored atmospheric haze (`painterly.gdshader`).
- **topdown**: the realistic materials with an orthographic isometric camera.
- **voxel**: every shape sampled into 0.25 m cubes, drawn with a single MultiMesh.

All geometry is built from primitives in code (no external assets), so the comparison is about style, not asset quality.
