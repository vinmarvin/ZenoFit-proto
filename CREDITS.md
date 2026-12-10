# Credits & Attribution

**ZenoFit** is a seated upper-body VR active-break game developed for the **Extended Reality (EF234711 / EA234505)** course at **Institut Teknologi Sepuluh Nopember (ITS)**.

> This file mirrors the in-game Credits source of truth ([`godot/core/credits.gd`](./godot/core/credits.gd)) and accounts for every 3D model (`*.glb`) and audio file (`*.ogg`) shipped in `godot/assets/`.

---

## Third-Party 3D Models (External Attribution)

| Asset | Creator | Source | License | Modifications |
| :--- | :--- | :--- | :--- | :--- |
| **Japanese Traditional Room** (`asset/Environment.glb` → `godot/assets/Environment.glb`) | [`jrevel`](https://sketchfab.com/jrevel) | [Sketchfab (`69175f3d695d4950b0cae35ecd3294df`)](https://sketchfab.com/3d-models/japanese-traditional-room-69175f3d695d4950b0cae35ecd3294df) ([short link](https://skfb.ly/ounpS)) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | Runtime cleanup via `DojoEnvironmentLoader`: stripped 28 stray external modular nodes outside the main room, shifted `+0.75 m` Z to center the room to the seated `BodyFrame`, clamped roughness `>= 0.65`, disabled real-time shadow casting, and enabled `CULL_DISABLED` on shoji surfaces. |
| **Rigged Low Poly Hand** (`asset/Objects/Hand_textured.glb` → `godot/assets/Hand_textured.glb`) | [`Stickman`](https://sketchfab.com/Stickman_moddeler) | [Sketchfab (`36e49d32be6b4ed68c99f07428fe27d9`)](https://sketchfab.com/3d-models/rigged-low-poly-hand-36e49d32be6b4ed68c99f07428fe27d9) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | Added custom skin texture (`Hand_textured_Hand_skin_texture.png`) and re-laid out UVs (back of hand top, palm bottom). Mirrored at runtime for the left hand, re-framed to the OpenXR palm convention via `ZenoHandVisual` (`godot/core/hand_visual.gd`) with Mint/Amber hand-identity markers, and disabled shadow casting. |
| **orb of Chi** (`asset/Objects/orb_of_chi.glb` → `godot/assets/orb_of_chi.glb`) | [`themighty808`](https://sketchfab.com/themighty808) | [Sketchfab (`5b9b6b38c601459e95b24184d68e3255`)](https://sketchfab.com/3d-models/orb-of-chi-5b9b6b38c601459e95b24184d68e3255) | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | Loaded via `ChiOrbProp` (`godot/mechanics/chi_orb_prop.gd`) for *Wide Split*; normalized to `0.085 m` radius, set unshaded with emission toned down (`0.16×`) for `gl_compatibility`, paired with `CPUParticles3D` sparks, and disabled shadow casting. |

---

## Generated 3D Assets (Final Build)

- **Zeno Mascot** (`asset/Zeno_WithTexture.glb` → `godot/assets/Zeno_WithTexture.glb`) — Original team mascot design generated with **Claude Sonnet 5.5** and prepared in **Blender** by the team (`19,414` tris, embedded PBR textures).
- **Karate Breaking Board** (`asset/Objects/KarateBoard.glb` → `godot/assets/KarateBoard.glb`) — Generated with **Claude Sonnet 5.5** and prepared in **Blender** (`604` tris, intact/split/splinter meshes and `Break` animation) for *Board Smash*, *Wide Split*, and *Torso Twist*.
  - **Reference Image Source:** [3mm Thickness Martial Arts Taekwondo Karate Paulownia Pine Wood Breaking Board (Made-in-China)](https://image.made-in-china.com/202f0j00BYCkIMemSqry/3mm-Thickness-Martial-Arts-Taekwondo-Karate-Paulownia-Pine-Wood-Breaking-Board.webp)

---

## Team-Created Procedural 3D Props (Blender)

Built procedurally in **Blender** by **Team ZenoFit** (`asset/Objects/*_build.py`):

| Prop | Files | Build Script | Triangles | Used In |
| :--- | :--- | :--- | :---: | :--- |
| **Bell-Rope Rig** | `asset/Objects/BellRig.glb` → `godot/assets/BellRig.glb` | `asset/Objects/bell_rig_build.py` | `4,516` | *Shoulder Press* |
| **Bokken Wooden Practice Sword** | `asset/Objects/Bokken.glb` → `godot/assets/Bokken.glb` | `asset/Objects/bokken_build.py` | `1,126` | *Bicep Curl*, *Lateral Raise* |
| **Meditation Hoop** | `asset/Objects/MeditationHoop.glb` → `godot/assets/MeditationHoop.glb` | `asset/Objects/hoop_build.py` | `4,752` | *Arm Circles* |
| **Iron Handpan** | `asset/Objects/Handpan.glb` → `godot/assets/Handpan.glb` | `asset/Objects/handpan_build.py` | `6,416` | *Orbit Flow* |
| **Tessen Folding Fan** | `asset/Objects/Tessen.glb` → `godot/assets/Tessen.glb` | `asset/Objects/tessen_build.py` | `1,418` | *Wrist Twist* |

---

## Audio Assets

### Third-Party Sound Effects (Shipped in Godot)

| Asset | Creator | Source | License | Usage & Modifications |
| :--- | :--- | :--- | :--- | :--- |
| **"wood hit.wav"** (`asset/Audio/WoodHit.ogg` → `godot/assets/audio/sfx/WoodHit.ogg`) | **VitaWrap** | Freesound `#345679` | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | Converted to OGG (`loop=false`); played on board breaks in *Board Smash*, *Wide Split*, and *Torso Twist* with combo pitch rise and slight pitch jitter. |
| **"Anime_charge_03"** (`asset/Audio/OrbCharge.ogg` → `godot/assets/audio/sfx/OrbCharge.ogg`) | **Euphrosyyn** (Freesound) via Pixabay | Pixabay `#96230` | [Pixabay Content License](https://pixabay.com/service/license-summary/) | Converted to OGG (`loop=false`); played during *Wide Split* chi gathering with swell-peak offset and smooth fade-out. |

### Background Music (Shipped in Godot)

- **Menu, Workout, and Results Themes** (`asset/Audio/MainMenu_BGM.ogg`, `Workout_Play.ogg`, `Workout_Complete.ogg` → `godot/assets/audio/`, imported `loop=true`) — *(Source/composer attribution pending; matches `godot/core/credits.gd`.)*
- **Zeno's synthetic voice** (`godot/assets/audio/zeno/*.ogg`) — Original ZenoFit dialogue generated locally with the `af_heart` voice of [hexgrad's Kokoro-82M](https://huggingface.co/hexgrad/Kokoro-82M) (Apache 2.0 model) using [kokoro-onnx](https://github.com/thewh1teagle/kokoro-onnx). Only the rendered clips ship in the game.

### Synthesized Sound Effects (Team ZenoFit)

- **Bronze bell (`bell_ring`), handpan notes in D Kurd (`handpan_0..7`), folding fan snap (`fan_snap`), chime, gong, menu click, miss** (plus procedural wood-crack fallback) — Synthesized in Godot at boot by **Team ZenoFit** (`godot/autoload/platform.gd`).

### Unshipped Audio in `asset/` (Not Included in Godot Build)

The following reference audio files exist in `asset/` outside `godot/` and are **not** shipped in the Godot build (bell and handpan audio in-game are synthesized procedurally in `godot/autoload/platform.gd`):

- `asset/freesound_community-handpan-c-97696.mp3` — [Pixabay (`musical-handpan-c-97696`)](https://pixabay.com/sound-effects/musical-handpan-c-97696/) ([Pixabay Content License](https://pixabay.com/service/license-summary/))
- `asset/BellSFX.mp3` — [Pixabay (`film-special-effects-big-bellburmese-367944`)](https://pixabay.com/sound-effects/film-special-effects-big-bellburmese-367944/) ([Pixabay Content License](https://pixabay.com/service/license-summary/))

---

## Engine, Standards & Tools

- **Godot Engine** (`4.7.2.stable`, MIT License — `GDScript`, `gl_compatibility` renderer)
- **OpenXR** (Khronos Group — Local / Seated Reference Space for PICO 4 Ultra & Meta Quest 2/3/3S)
- **Godot OpenXR Vendors Plugin** (`5.2.0`, `godot/addons/godotopenxrvendors/` — Khronos, Meta, PICO, Android XR, and Magic Leap loaders under their respective licenses)
- **Blender** (procedural 3D modeling, asset preparation, and inspection)

---

## Development Team

**Team ZenoFit — Group 4 (Lebah Ganteng)** · **Institut Teknologi Sepuluh Nopember (ITS)**

| Name | GitHub | Role |
| :--- | :--- | :--- |
| Muhammad Naufal Dzakwan | [@Mafuruko](https://github.com/Mafuruko) | Project Manager & UI Designer |
| Muhammad Rafi Budiman | [@Gembut](https://github.com/Gembut) | Asset Manager |
| Rynofaldi Damario Dzaki | [@RYDDZ2](https://github.com/RYDDZ2) | Game Developer |
| Ryan Marvin Sirait | [@vinmarvin](https://github.com/vinmarvin) | Game Developer |

---

## Disclaimer

> ZenoFit is a preventive seated active-break game for screen workers and gamers, and is **not** a medical or therapeutic device.
