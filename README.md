# ABZA Shader

A shader pack made for the **ABZA** modpack (Minecraft 1.20.1, Forge), built on [Sundial Lite](https://github.com/GeForceLegend/Sundial-Lite) by GeForceLegend.

The pack is dedicated to the ABZA modpack. It runs in other 1.20.1 Forge setups with Oculus, but the planets and their skies come from the modpack; see [Outside the modpack](#outside-the-modpack).

![Earth at midday: a cherry grove by a lake](https://raw.githubusercontent.com/RinkyDinkyNooble/abza-shader-pack/main/curseforge/images/earth-day.jpg)

| Requirement | Version |
|---|---|
| Minecraft | 1.20.1 |
| Forge | 47 |
| Oculus | 1.8.0, with Embeddium |
| OptiFine | Not supported: the light shafts, reflections and far terrain need Iris's custom images and storage buffers, which OptiFine doesn't have |
| Distant Horizons | Not supported since 4.0.0: Shaders Companion's far terrain replaces it |
| [Shaders Companion](https://github.com/RinkyDinkyNooble/shaders-companion) | Optional, 4.6.0 or later for everything: far terrain, flashlights, gun lights and muzzle flashes that cast shadows, mirrors in water, glass and furniture mirrors, steady ambient occlusion, the Auto-PBR Material Engine, modded liquids, drops on the screen, world-space fog and clouds, shimmering hot air. Its versions for Minecraft 1.21.1 to 26.3 (Iris, NeoForge or Fabric) are at 4.1.0-beta and come with ABZA Shader 4.1.0-beta |

## Presets

"Profile" on the main shader screen sets the options that cost most at once, each preset adding features to the one before. Looks stay as you set them: exposure, TAA style, motion blur, and the three that have a price (Voxel parallax, Entity parallax, Surround reflections only). Any option can still be changed by hand afterwards. "ABZA modpack", on the same screen, makes water on Earth reflect the modpack's large square sun. It is off until you turn it on, and the presets leave it as you set it. In this download the presets turn every Shaders Companion feature off; the copy of the pack that the mod installs turns them on as listed.

| Preset | What it sets |
|---|---|
| Low | Realistic clouds with the high cloud layer, sharp shadows from a 1024-pixel map (your own shadow, not mobs'); no reflections, ambient occlusion, light shafts, fog or puddles |
| Medium | Low plus ambient occlusion, light shafts and volumetric fog, underwater caustics, rain puddles and ripples, 2x texture filtering |
| High (default) | Medium plus reflections, soft, contact, coloured and cloud shadows and a 2048-pixel shadow map. In the mod's copy also reflections of what is off screen, modded liquids, and flashlights lit like the sun ("Sun-Style Flashlights"; Low and Medium light them more simply) |
| Ultra | High plus depth of field, mob shadows, a 4096-pixel shadow map and 4x texture filtering. In the mod's copy also mirrors in water and glass |
| Max | Only in the mod's copy: Ultra plus the Auto-PBR Material Engine, up to four mirrors at once, mirrors on Modern Furniture Forked's furniture, every pixel tracing its own rough reflection, drops on the screen, shimmering hot air, and the experimental World-Space Fog, Fluid Fog Dynamics and Volumetric Cloudscapes |

## Gallery

| | |
|---|---|
| ![Earth at dusk: glowing ores](https://raw.githubusercontent.com/RinkyDinkyNooble/abza-shader-pack/main/curseforge/images/earth-dusk-ores.jpg) | ![Earth's night sky in the modpack](https://raw.githubusercontent.com/RinkyDinkyNooble/abza-shader-pack/main/curseforge/images/earth-night-sky.jpg) |
| Earth at dusk: glowing ores | Earth's night sky in the modpack |
| ![Rain at night](https://raw.githubusercontent.com/RinkyDinkyNooble/abza-shader-pack/main/curseforge/images/earth-rain.jpg) | ![Cinder under Eden](https://raw.githubusercontent.com/RinkyDinkyNooble/abza-shader-pack/main/curseforge/images/cinder.jpg) |
| Rain at night | Cinder: ash haze and lava glow under Eden |
| ![The Moon](https://raw.githubusercontent.com/RinkyDinkyNooble/abza-shader-pack/main/curseforge/images/moon.gif) | ![Cinder's Eye Lands](https://raw.githubusercontent.com/RinkyDinkyNooble/abza-shader-pack/main/curseforge/images/cinder-eye-lands.gif) |
| The Moon, with Earth overhead | Cinder's Eye Lands |
| ![Aiming a TaCZ optic](https://raw.githubusercontent.com/RinkyDinkyNooble/abza-shader-pack/main/curseforge/images/optics.gif) | ![Mobs and the player reflected in dark glass](https://raw.githubusercontent.com/RinkyDinkyNooble/abza-shader-pack/main/curseforge/images/reflection-entities.jpg) |
| TaCZ optics | With Shaders Companion: you and the mobs beside you in glass |

## What it adds to Sundial Lite

- **Ad Astra's sky:** the sun, moon and planets Ad Astra draws are the visible ones, and the shader's light, shadows and light shafts come from that same sun. Water reflects the sun's square shape. Ad Astra's coloured stars keep their colours, and on airless worlds they stay visible by day.
- **Planet fog** in each biome's own fog colour, from the ground to the horizon, Shaders Companion's far terrain included.
- **Exposure modes** (Post processing): Steady (the default) follows the time of day, the weather and the world, never where you look, and "Night lift" sets how much it brightens nights and caves; Metered (Sundial's own) follows the brightness on screen; Off keeps one exposure per world. Dark worlds stay dark in every mode.
- **Glowing ores,** vanilla and modded: only the ore-coloured pixels glow.
- **Shading where blocks meet:** crease shading on top of screen-space ambient occlusion, and vanilla's block corner shading. Ambient occlusion and ray-traced bounce light each have a switch (Lighting).
- **Steady rough reflections:** reflections on rough metal, polished stone and wet ground are averaged over frames, so they don't crawl with grain while you walk; "Rough reflection rays" (Reflections) traces them on part of the screen each frame.
- **With Shaders Companion:** with the [Shaders Companion](https://github.com/RinkyDinkyNooble/shaders-companion) mod installed, water and stained or tinted glass work as mirrors (up to four at once) that show yourself, the mobs and buildings behind you and the mod's far terrain, with the pack's own light and shadows. Other shiny surfaces reflect what is off screen, lamps' glow included. Ambient occlusion comes from the mod's copy of the blocks around you, so it doesn't change with the view; the Auto-PBR Material Engine gives blocks and items without PBR maps their material; held items can reflect the world; in rain the ground under glass roofs stays dry. Without the mod, shiny surfaces reflect what is on screen and rough ones the glow of the sky and the lamps. The mod installs its own copy of this pack as `ABZA Shader.zip`, whose presets turn these on step by step: mirrors from Ultra, the material engine in Max, held items only by hand. In this download all of them are off until you turn them on (Shaders Companion screen). Indoors, reflections nothing can reach show the room's own light instead of black.
- **Flashlights and gunshots** (with Shaders Companion): flashlights and gun lights shine a beam with shadows from blocks, mobs and plants, in reflections too, and TaCZ's muzzle flashes light up what is around them. "Sun-Style Flashlights" gives the beams soft shadows, coloured light through stained glass, and light in fog, rain and snow. "Ground-Cast Plant Shadows" (off by default) keeps the shadows of plants off the plants behind them. Which items shine is set in the mod (its README, "Lamps").
- **Lava and liquids:** "Molten lava" turns lava into dark crust plates drifting on glowing cracks, and "Liquid Lens Simulation" leaves drops of water or lava on the screen when you come out (both off by default). With Shaders Companion, modded liquids get their own colour, waves and fog inside them, near and in the far terrain, and any liquid's drops take its look and slide, smear and fly off as you move.
- **Thin glass:** glass bends what is behind it only by its surface detail, like a window pane, so a room seen through a window stays in place ("Thin glass", Water and glass).
- **Sunshine sheen:** a soft sunlit highlight on ground and grass, plants that glow when lit from behind, and darker shade.
- **Speed:** clouds and light shafts are computed at half resolution and smoothed over frames, reflections reuse the clouds already on screen, and the Nether, the End and Umbra skip the shadow pass. Costly settings go much lower than in Sundial, with separate switches for entity, player and block-entity shadows.
- **Mod fixes:** no ghost rings when aiming TaCZ optics and no mirror glare on held glass.

## Outside the modpack

- The large square sun, the moon and the planets in Earth's sky come from the modpack's Ad Astra sky files, not from the shader. Without them, Earth shows Minecraft's usual sun and moon, and the shader lights the world from those. Keep "ABZA modpack" off there, so water reflects Minecraft's sun at its own size.
- Interloper, Cinder, Eden, Umbra and their orbits exist only in the modpack. The Moon and the Earth and Moon orbits come with Ad Astra.
- Dimensions from other mods use the pack's base settings: Sundial's look with ABZA's shared changes. The Nether and the End use Sundial's own.
- Glowing ores cover the modpack's ore mods; ores from other mods render normally.

## Known issues

- Taking a TaCZ gun for the first time can show long dark spikes under the terrain. Reloading shaders (F3+R) fixes it; stock Sundial does it too.
- Zombie Awareness's blood marks aren't drawn with shaders on.

## Credits and licence

- **Sundial Lite** is made by GeForceLegend and released under the GNU General Public License v3.0 ([GitHub](https://github.com/GeForceLegend/Sundial-Lite), [Modrinth](https://modrinth.com/shader/sundial-lite), [CurseForge](https://www.curseforge.com/minecraft/shaders/sundial-lite)). ABZA Shader is an independent fork, not affiliated with or endorsed by GeForceLegend, released under the same licence.
- Sundial's own readme and changelog are included as `Sundial-Readme.md` and `Sundial-Changelog.md`. They describe Sundial Lite itself: its supported versions, OptiFine among them, are not ABZA Shader's (see the requirements above). Code Sundial includes from others keeps its original notices in the files.

## Files

- `shaders/abza/`: ABZA's own code. `shaders/abza/worlds/` holds each world's settings.
- `shaders/world0` and `shaders/world_*`: one folder per world, mapped in `shaders/dimension.properties`. They are copies of the root programs with each world's defines.
- Everything else under `shaders/` is Sundial Lite v1.2.0 with ABZA's changes.
