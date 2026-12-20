---
name: visual-concept-check
description: >-
  Quantitatively compares the actual GPU-rendered frame against Neo Cyberpunk concept art
  scoped to the current task context. Automatically iterates up to 2 fix attempts if
  similarity < 80%, then escalates with a side-by-side image and root-cause analysis.
  Activate after every visual, shader, lighting, texture, 3D model, or camera change.
---

# Visual Concept Alignment Check (`syndwars-godot`)

Run this workflow **after every visual change** (shaders, lighting, post-process, textures, terrain, buildings, street props, vehicles, characters, atmosphere, or camera).

---

## Step 1: Capture the Actual Rendered Frame

Never judge visuals from `--headless` (dummy renderer) alone. Capture a real rendered frame from `./dist/syndwars-godot.x86_64` (built via `make build`):

- Always capture a real **fullscreen** GPU-rendered frame using `--fullscreen --screenshot` into `<appDataDir>/brain/<conversation-id>/scratch/render_current.png` so the captured image has full-screen resolution, widescreen aspect ratio, and DPI comparable to the concept art (e.g., `./dist/syndwars-godot.x86_64 --fullscreen --screenshot=<path> [--focus-bridge | --cam=x,y,z,yaw,pitch,zoom]`; on Wayland pass `XDG_RUNTIME_DIR=/run/user/$(id -u)` if unset).
- On the Arch Wayland host, run the screenshot command with `BypassSandbox: true` (the sandbox does not expose the Wayland socket) and pass writable XDG/Wayland env vars:
  `XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-1 XDG_DATA_HOME=/tmp/syndwars-godot-smoke XDG_CONFIG_HOME=/tmp/syndwars-godot-smoke ./dist/syndwars-godot.x86_64 --fullscreen --screenshot=<path> [--focus-bridge | --cam=x,y,z,yaw,pitch,zoom]`
  (Note: `--screenshot` automatically hides debug overlays such as `status_label` and `perf_profiler`.)
- If no display server or screenshot capture succeeds in the environment, **report the block honestly** — never fabricate similarity scores from code alone.

---

## Step 2: Load Concept Art & Close-Up Texture/Shader Crops

Use `read_file` to inspect **both** the captured render and the relevant canonical reference(s):
- Bridges, canals, canal vegetation/moss, concrete walls, vehicle gates: `docs/art/concept-city tactical-gates.jpeg`
- City, lighting, wet asphalt, puddles, canals, roads, buildings: `docs/art/concept-city-tactical.jpeg`
- Units, silhouettes, vehicles: `docs/art/concept-units.jpeg`
- Specific tactical combat / bank / explosion / HUD scenes: `docs/art/redesigned-screenshots/`

**Close-up Crop Rule (Mandatory for Texture, Shader, Moss/Foliage, Water, Puddle, or Grime Tasks)**:
Whenever the task touches textures, shaders, surface wear, moss, foliage, water, or puddles:
- Extract a 1:1 `640x360` close-up crop around the modified region from `<appDataDir>/brain/<conversation-id>/scratch/render_current.png` and a matching close-up crop from the canonical concept art using `magick` (e.g., `magick <img.png> -crop 640x360+<x>+<y> +repage <crop.png>`).
- Inspect **both** `640x360` crops via `read_file` with `MediaResolution: "high"` alongside the full frames so blocky geometry placeholders and blurry/washed shaders are never overlooked.

**Context scoping rule**: evaluate similarity **strictly for the scope of the current task** — if only canal moss or puddles were modified, score only those modified elements and surrounding surface blending (do not penalize unrelated parts such as missing HUD or untouched props).

---

## Step 3: Compute 4 Sub-Scores & Enforce Hard Gate (`0%–100%`)

Score each applicable criterion strictly within task scope (`0%–100%`):
1. **Geometry & Silhouette** (3D shape, proportions, edges, ink outline cleanliness).
2. **Textures & Surface Detail** (organic irregularity, surface variation, foliage/moss fronds, panel seams, lack of primitive look).
3. **Shaders & Material Response** (wetness, roughness contrast, runoff streaks, algae/damp darkening, reflections, lightmap integration).
4. **Palette & Value Contrast** (colors, muted realism vs. oversaturated solids, ambient darkness vs. focal highlights).

**Hard Gate & Primitive-Placeholder Cap**:
- **Primitive-Placeholder Cap**: If any organic or detailed surface element in scope (moss, vines, foliage tufts, puddles, runoff stains, water ripples) visibly renders as flat rectangular boxes/cubes or untextured uniform color blocks, cap **Textures & Surface Detail** at **`<= 60%`** (automatic fail).
- **Pass Condition**: Verification passes ONLY if **Overall Scoped Similarity `>= 80%`** **AND every applicable sub-score `>= 75%`**.

Report:
- **Sub-scores**: Geometry `XX%`, Textures/Detail `XX%`, Shaders/Material `XX%`, Palette/Contrast `XX%`
- **Overall Scoped Similarity**: `XX%`
- **Matches** (what aligns with concept art)
- **Mismatches** (exact visual gaps causing score loss)

---

## Step 4: Automatic Fix Loop (if Overall `< 80%` OR any sub-score `< 75%`, max 2 attempts)

- **If Overall `>= 80%` and all applicable sub-scores `>= 75%`**: verification passes; report the scores and proceed.
- **Otherwise** (if auto-fix attempts `< 2`):
  1. Diagnose the exact root causes of the mismatches.
  2. Edit the relevant shaders, materials, textures, lighting, or 3D geometry generators.
  - When generating replacement seamless textures with `image-generator`, invoke calls **sequentially** (parallel bursts can hit HTTP 503 capacity errors) and resize outputs to `512x512` PNG via `magick` to preserve the 60 FPS VRAM budget.
  3. Rebuild (`make build`), run `make test-headless` / `make check`, re-capture the render, and re-score (**Step 2–3**).

---

## Step 5: Escalate with Side-by-Side Image After 2 Failed Attempts

If after **2 automatic fix attempts** the scoped similarity is still **`< 80%`**:

1. Generate a labeled side-by-side comparison PNG saved to `<appDataDir>/brain/<conversation-id>/visual_comparison_<task_slug>.png` using `magick`:
   ```bash
   magick \
     \( docs/art/concept-city-tactical.jpeg -resize 1280x720^ -gravity center -extent 1280x720 -gravity North -fill white -undercolor '#000000AA' -pointsize 28 -annotate +0+12 " Concept Art " \) \
     \( "<appDataDir>/brain/<conversation-id>/scratch/render_current.png" -resize 1280x720^ -gravity center -extent 1280x720 -gravity North -fill white -undercolor '#000000AA' -pointsize 28 -annotate +0+12 " Current Render " \) \
     +append "<appDataDir>/brain/<conversation-id>/visual_comparison_<task_slug>.png"
   ```
   *(Swap the left image for the concept art matching the current task if not `concept-city-tactical.jpeg`.)*
2. Present to the user:
   - Clickable link to the side-by-side comparison image and current similarity `%`;
   - **Root-cause analysis**: clear explanation of *why* `>= 80%` could not be reached automatically in 2 passes (e.g., geometric vs. shader constraints, art-direction trade-offs, performance budget);
   - **Proposed change list** for the user to confirm before making further structural/art-direction changes.
