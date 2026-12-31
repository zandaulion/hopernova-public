# Meshy.ai 3D Asset Guide — Hopernova

`Hopernova` is built with an **automatic drop-in 3D asset loader** (`scripts/model_library.gd`).
Right now, every character, planetoid, collectible, and background asteroid renders with a stylized procedural 3D fallback so you can play immediately. As soon as you drop a Meshy-exported `.glb` into `assets/models/` using the filenames below, Godot automatically loads, centers, and scales it to match the gameplay physics — **no code edits required**!

---

## Drop-In Asset Table

| Filename (`assets/models/...`) | Role | Target Poly Budget (Android) | Notes |
|---|---|---|---|
| `ship.glb` | The player's ship | ~6k tris | Y-up, nose along `-X`, wings along `Z` (how Meshy produced the current one); the loader turns it a half-turn to face `+X` and scales its widest side to `1.6 m`. If a new model faces another way, change `rotation.y` and `nozzle` in `ModelLibrary.create_ship_visual`. Leave the engine at the back open: the game draws the flame there. |
| `planet_crystal.glb` | Amethyst Crystal Planetoid | 3k – 6k tris | Roughly spherical so collision matches cleanly; crystal spires look awesome! |
| `planet_ice.glb` | Cerulean Ice Planetoid | 3k – 6k tris | Spherical core with sculpted icy craters & cyan crystal ridges. |
| `planet_ringed.glb` | Gilded Ringed Planetoid | 3k – 6k tris | Spherical core (can include sculpted golden ring or obsidian inlays). |
| `planet_amber.glb` | Solar Amber Planetoid | 3k – 6k tris | Spherical volcanic/obsidian core with glowing warm amber veins. |
| `star_orb.glb` | Collectible Starlight Orb | 500 – 1.5k tris | Floating celestial gem/star artifact; rotates & bobs in-game. |
| `asteroid_bg.glb` | Parallax Background Rocks | 400 – 1k tris | Instanced ~18 times in deep background for 3D parallax depth. |

---

## Copy-Paste Meshy.ai Prompts (Starlight Calligraphy Style)

Use **Meshy-4 / Latest**, **Stylized / Hand-Painted / Game Asset** aesthetic, and enable **PBR Maps** (Albedo, Roughness, Metallic, Normal, Emission if available):

### 1. Ship (`ship.glb`)
> Stylized small single-seat starship for a mobile game, compact rounded hull in pearl white with deep midnight-navy panels, short swept wings with glowing cyan tips, bubble cockpit canopy with golden glass, one round engine nozzle at the back, small tail fin, gold accent stripes, clean readable silhouette from the side, stylized PBR game asset, no background, centered

The game adds the engine flame, trail, dust, sparks, heat glow and alarm light itself, so the model needs none of them.

The current `ship.glb` came from this prompt through Meshy text-to-image (nano-banana), then image-to-3D with meshy-t2.5 smart topology at 6,000 faces and a meshy-7 texture. Its textures were scaled from 2K to 1K before it went in, which took the file from 7.5 MB to 1.9 MB.

### 1b. The other 21 ships (`ships/<id>.glb`)
Made on 2026-12-24 the same way as `ship.glb`: one nano-banana concept each, then image-to-3D
(meshy-t2.5 smart topology, 6,000 faces, meshy-7 texture, GLB only). About 15 credits a ship
plus 3 for the concept. Every prompt was this frame with a different body in the middle:

> Stylized small single-seat starship for a mobile game: *<body, e.g. slim needle-nosed dart interceptor with small forward canards and sharp delta wings>*. Hull mostly pearl white and light grey with deep midnight-navy panels and a few gold accents, glowing cyan wing tips, golden glass cockpit, one round engine nozzle at the back. Three-quarter top view, nose pointing left, clean readable silhouette, stylized PBR game asset, plain dark background, centered

The pearl-white hull is on purpose: the game multiplies each model's albedo toward the
pilot's colour (`ModelLibrary.tint_model`), so white takes the colour and navy stays dark.
Each texture was shrunk to 512 px JPEG inside the GLB (about 0.3 MB a ship, 6.3 MB for all
21). Most models come out facing `-X`; `ShipCatalog` holds each one's yaw (saucer 0, beetle
and pod a quarter turn), found from top-view renders. A new ship needs a catalogue row and
its file; the loader scales it to 1.6 m along its longest side and puts the flame at the
middle of its tail.

### 2. Amethyst Crystal Planetoid (`planet_crystal.glb`)
> Stylized miniature sci-fi planetoid sphere, dark royal violet rocky surface covered with glowing magenta and gold crystalline spires emerging from craters, compact spherical silhouette, vibrant hand-painted PBR mobile game asset, no background, centered

### 3. Cerulean Ice Planetoid (`planet_ice.glb`)
> Stylized miniature frozen planetoid sphere, deep midnight-teal obsidian ice crust with glowing electric-cyan crystal fissures and sculpted crater rims, compact spherical silhouette, stylized PBR mobile game asset, centered

### 4. Gilded Ringed Planetoid (`planet_ringed.glb`)
> Stylized miniature celestial planetoid sphere, dark indigo stone etched with ornate glowing gold astronomical calligraphy lines and ancient star inlays, compact spherical core, stylized PBR mobile game asset, centered

### 5. Solar Amber Planetoid (`planet_amber.glb`)
> Stylized miniature volcanic asteroid planetoid sphere, charcoal-indigo faceted rock with glowing molten amber starlight cracks and smooth crater ridges, compact spherical silhouette, stylized PBR mobile game asset, centered

### 6. Starlight Orb (`star_orb.glb`)
> Stylized glowing golden four-point starlight crystal artifact encircled by a thin luminous cyan celestial ring, floating collectible game icon, clean low-poly stylized PBR asset, centered

### 7. Background Asteroid (`asteroid_bg.glb`)
> Stylized low-poly faceted deep-space asteroid rock, dark indigo and slate stone with subtle glowing cyan mineral flecks, stylized PBR game prop, centered

---

## Recommended Meshy Export Settings for Android Performance

1. **Format:** `.glb` (binary glTF 2.0 — native & fastest in Godot 4).
2. **Topology / Decimation:** Use Meshy's **Remesh / Reduce Polygons** before exporting to stay inside the triangle budgets above.
3. **Texture Resolution:** `1024x1024` (or `512x512` for `star_orb.glb` and `asteroid_bg.glb`) to keep APK size lean and VRAM smooth at 60 FPS on Android.
4. **Making Emissive Details Pop in Godot:**
   - Godot's `WorldEnvironment` already uses **ACES Filmic tonemapping + HDR Glow (`threshold = 1.0`)**.
   - In Godot Editor, double-click an imported `.glb` -> **Materials** tab -> enable **Emission** on bright accents (e.g., visor, crystal veins) and bump `emission_energy_multiplier` to `2.0–3.5` for instant neon bloom!
   - Planetoids automatically receive a glowing Fresnel atmosphere shell (`shaders/planet_atmosphere.gdshader`) and pulsing orbital gravity ring (`shaders/gravity_ring.gdshader`) around your Meshy mesh!
