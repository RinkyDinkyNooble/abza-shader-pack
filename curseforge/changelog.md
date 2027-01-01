# Changelog

## 4.6.0-beta (2027-01-01)

Flashlights, gun lights and muzzle flashes need Shaders Companion 4.6.0-beta. There was no 4.4.0 or 4.5.0.

- **Shadow-Casting Flashlights**: flashlights and gun lights shine a beam, with shadows from blocks, mobs and plants, on water and metal and in reflections. On in every preset of the mod's copy.
- **Sun-Style Flashlights**: the beams are lit by the sun's own code: soft shadows that sway with the plants, coloured light through stained glass and water, and beams that show in fog, rain and snow. It costs some FPS while a light shines. On in High, Ultra and Max; off, a simpler light takes its place.
- **Ground-Cast Plant Shadows** (off by default): in a flashlight, the shadows of grass, flowers and crops fall on the ground, walls and mobs, but not on the plants behind.
- **Muzzle Flash Lighting**: gunshots of TaCZ light up what is around them, with shadows. The option sets how brightly; 0 turns it off.
- **A new anti-aliasing style, Stable**, is the default. Thin lights no longer flicker while you walk or turn, and glints on water stay calm in a turn. Smooth and Sharp are still there under "TAA style".
- Glossy reflections of far lamps no longer swell and fade while you stand still.

If you play on Low or Medium in the mod's copy, choose your preset once more after the update, or Sun-Style Flashlights stays on.

Fixed:
- Water behind glass no longer glows red in rain.
- Sunlight no longer shines through rock into caves.
- Mirrors no longer show fine dots with TAA style Sharp or with anti-aliasing off.
- Name tags cast no shadow.

Known in this beta:
- In your own hand the light shines along your line of sight, so a shadow stands right behind what casts it and can look like a dark copy of it, most of all in grass. Ground-Cast Plant Shadows takes it off the grass, but then light goes through dense grass onto plants far behind it.
- Muzzle flashes don't show in fog, and neither do beams with Sun-Style Flashlights off.
- Reflections of what is off screen, and light shafts, can still let a little sun through rock.
- Water and glass seen in a mirror can still glow red in rain.
- When a far lamp goes out, its reflection on far surfaces takes about a second to fade.
- Glossy reflections still leave a faint trail while you walk.

Tell us what you think of the flashlights' shadows in grass, and whether Ground-Cast Plant Shadows looks better to you on or off.

## 4.3.0-beta (2026-12-28)

- **Real-Time Mirrors on furniture** (needs Shaders Companion 4.3.0-beta): the mirrors of Modern Furniture Forked show you and the room as sharply as water and glass do. Planar Mirrors and the Auto-PBR Material Engine both have to be on, as they are in the mod's Max preset.
- Blocks that are drawn at full light, such as other mods' lamps, glow in Shaders Companion's far terrain as they do close by.

Fixed:
- Block faces with a bright line at one edge no longer show a thin piece of it at the opposite edge.

Known in this beta:
- With "Mirror planes" at 1, a much larger window or lake takes the mirror's place, and the mirror shows its old reflection.
- A mirror seen in another mirror is a plain plate.
- Glossy reflections still leave a faint trail while you walk, and reflections on far water can flicker.

## 4.2.0-beta (2026-12-25)

- **Thermal Air Simulation** (Atmosphere screen, needs Shaders Companion 4.2.0-beta): the air over lava, fire and running machines shimmers, and so do hot ground by day and the Nether. It is on in the mod's Max preset only. "Heat of hot blocks" and "Heat of hot places" set how strong it is.
- Players and vehicles that Shaders Companion 4.2.0-beta shows past the render distance are lit by their real shape.

If you play on the mod's Max preset, choose Max once more after the update, or the hot air stays off.

Known in this beta:
- Reflections and mirrors don't show the shimmer, and lava far away has none.
- Glossy reflections still leave a faint trail while you walk, and reflections on far water can flicker.

## 4.1.0-beta (2026-12-20)

This update is about fog and clouds. The three big ones need Shaders Companion 4.1.0-beta, are experimental, and are on in the mod's Max preset only:
- **World-Space Fog**: mist lies in valleys and over water, leaves ridges clear and stays out of closed rooms, and light shafts cut through it. Rain and its haze are only where it rains. On Earth and Eden.
- **Fluid Fog Dynamics**: near you the fog moves like air, around buildings and through open doors, and players, mobs and vehicles leave a wake.
- **Volumetric Cloudscapes**: low clouds that mountains reach into and you can fly through.

Also new:
- **World-Synced Skies**: with the mod, everyone in a world sees the same clouds in the same place.
- **Cloud quality** for realistic clouds, from Low to Extreme.
- **Live Held-Item Lighting** (off by default, needs the mod): lamps, doors and windows light your hand and what it holds from their own side.
- **Rough reflections** (Reflection screen): Soft light only gives concrete, worn metal and other rough blocks a plain glow in place of traced reflections, for slow computers.
- The menu is easier to read: shorter descriptions in one layout, units on the buttons, and an Extra features screen for odd options. The Profile button reaches every preset. "ABZA modpack" is no preset any more, only its own switch.
- The presets also set Half-resolution clouds, Half-resolution light shafts, Cloud in reflection, Reuse clouds in reflections and Entity PBR Materials, which they used to leave alone.
- World-space reflections beside the mod's Surround Reflections now only adds yourself, and no longer takes 110 MB of video memory for blocks the mod shows already.

If you play on the mod's Max preset, choose Max once more after the update: it has new options, so your saved settings show as Custom, without the fog and the clouds.

Fixed:
- Creepers and lit TNT flash white before they explode, and hurt mobs turn red.
- Mobs and vehicles near you have soft shade again and darken the ground under them.
- Experience orbs near lamps show again.
- At a low sun, far hills cast shadows in every direction.
- Reflections show the shade of clouds.
- Glass and mirrors beside a step between two glass walls no longer turn see-through at shallow angles.
- Liquids of other mods get darker in rain and keep their own fog behind glass, and a dry room behind stained glass looks dry from under water.
- No trails or gaps in clouds while you fly, and no ghost of the old place after a teleport.
- The item in your hand stays sharp while you look up and down.
- The Nether, the End and Umbra run a little faster, as they no longer draw shadows nobody sees.

Known in this beta:
- Glossy reflections still leave a faint trail while you walk, most beside lamps.
- Reflections on far water can flicker, most with the Sharp TAA style. "Distant wave smoothing" (Extra features, off by default) makes far water calmer and flatter.

## 4.0.0-beta (2026-12-06)

- Distant Horizons is no longer supported; Shaders Companion's far terrain replaces it. Remove Distant Horizons when you update: this pack no longer works with it.
- **Star-tinted moonlight** (off by default, Sky screen): on Eden, moonlight on the ground takes the red sun's colour, as the moonlit sky, clouds and fog already do.
- Fixed: looking up at the water's surface from below, part of the sky through it got extra water fog.
- Menu text: the High preset's description no longer lists depth of field, which Ultra turns on, and the "ABZA modpack" and exposure descriptions are corrected.
- Fixed in Shaders Companion's reflections: hot modded liquids and light sources in the far terrain glow as they do on screen; window reflections show the far terrain's shadows; with "Cloud shadows on far terrain" off, the mirror view leaves them off too.
- Fixed: clouds near the horizon lost their sunset glow a little early; a thin TAA error along the screen's edges with the Sharp TAA style; rain cover and sky light read the wrong block column very far from the world's centre.
- Fixed with Voxy: its water didn't compile with "Mod water detection" on, and reflections on its far terrain now work as they do on Shaders Companion's far terrain.
- Fixed: the Max preset with World-space reflections on turned the shaders off: the reflection pass needed more textures at once than Oculus allows.

## 3.1.0 (2026-12-05)

- New "Lava and liquids" screen.
- **Molten lava** (off by default): lava as dark crust plates drifting on glowing cracks in the colours of its heat, with options for its temperature, crust, flow speed and tint.
- **Drops on the screen** (off by default): after you leave water or lava, drops cling to the screen, slide down and dry. With [Shaders Companion](https://www.curseforge.com/minecraft/mc-mods/shaders-companion) 3.1.0, any liquid's drops take its colour and thickness, and they slide, smear, leave drying trails and fly off as you turn, move and shake the view. On in the mod's Max preset.
- **Modded liquids** (with Shaders Companion 3.1.0): each modded liquid gets its own colour, waves and gloss, its own fog while you are inside it, and the same look past your render distance in the mod's far terrain. Each liquid can be changed in the mod's config/shaderscompanion/fluids.txt. On from the High preset up in the mod's copy of the pack.
- In this download, drops on the screen and modded liquids are off in every preset, like the other Shaders Companion options.

## 3.0.3 (2026-12-01)

- Enchantment glint on Minecraft 26.3 (Shaders Companion's version for it, with Iris) shows at its usual strength. Minecraft 26.3 draws glint in a new way, and it came out at about half strength. Nothing changes on other versions.

## 3.0.2 (2026-11-29)

- Rain puddles now form on metal blocks too. With Shaders Companion's Auto-PBR Material Engine on, blocks it gives a metal look (many decorative modded blocks among them) stayed dry in the rain while the grass beside them got puddles. Resource packs' metal blocks take puddles too.

## 3.0.1 (2026-11-28)

- With "Reflections from the mod only" on (Shaders Companion screen) and the mirror view off, water past your render distance reflected only the sky while the water nearer reflected the buildings and hills. It now reflects them too.

## 3.0.0 (2026-11-27)

- With [Shaders Companion](https://www.curseforge.com/minecraft/mc-mods/shaders-companion) 3.0.0: the mod's far terrain past your render distance is lit, fogged and shaded by this pack like the land around you, water included ("Far terrain", Shaders Companion screen). Under "Far terrain effects": far mountains, hills and trees cast shadows from the sun and the moon, clouds shadow the far land, and far mountains hide the sun from the haze in their shadow. Reflections and the mirror show the far terrain too. While Distant Horizons draws far terrain, its terrain is shown instead, as before.
- Depth of field is off by default and in the High and ABZA presets.

## 2.0.0 (2026-11-22)

- New presets: Low, Medium, High, Ultra and ABZA replace Potato, Standard, High, Ultra and Max. Each adds features to the one before. Low has the clouds and your own shadow; Medium adds ambient occlusion, light shafts, fog, underwater caustics and puddles; High, the default, adds reflections, soft, coloured and cloud shadows and depth of field; Ultra adds a 4096-pixel shadow map and mob shadows. ABZA is High with "ABZA modpack" on. Presets no longer change exposure, TAA style, motion blur or the look options, so those stay as you set them.
- The defaults are High's: a 2048-pixel shadow map, coloured shadows from glass, cloud shadows, underwater caustics and depth of field are on, and mob shadows are off (your own stays).
- A new menu. The main page holds Profile, "ABZA modpack" and the screens; each screen shows its common options first and the rest under Advanced, and a Shaders Companion screen holds every option that needs the mod. Every option's description starts with what it costs (Low, Medium, Heavy or EXTREME). Saved settings carry over.
- Reflections on rough surfaces (metal, polished stone, wet ground) are averaged over frames, so they no longer crawl with grain while you walk. "Rough reflection rays" (Reflections) traces them on part of the screen each frame for frame rate; Half by default.
- TAA no longer leaves thin lines behind things you walk past. A sharper "TAA style" is new (Post processing); Smooth, Sundial's own, stays the default.
- Closed rooms and caves no longer change brightness with the time of day outside (Steady exposure).
- No more grainy trail in the clouds behind mobs and posts moving across the sky, and no dark speckled trails beside your hand and held items while they move.
- The block selection outline no longer darkens the blocks around it.
- Metals keep their texture in reflections, resource packs' metals included, instead of turning into one flat colour.
- On AMD and Intel graphics, several spots that could show black or flashing pixels are fixed: flat areas with sharpening on, the centre of the screen, Distant Horizons terrain seen edge-on.
- The rain haze no longer applies under water or in lava.
- New options from Sundial Lite's updates since 1.2.0, off by default: "Sub-surface scattering fade" (Shadows > Advanced), "Smooth light on water and glass" (Lighting > Advanced), "Depth-relative refraction" (Water and glass > Advanced) and "Smooth horizon" (Sky and clouds > Advanced).
- With [Shaders Companion](https://www.curseforge.com/minecraft/mc-mods/shaders-companion) 2.0.0: up to four mirrors at once, steady ambient occlusion that doesn't change with the view, reflections of what is off screen that keep lamps' glow and are shaded like the screen, the Auto-PBR Material Engine, held items that reflect the world, and an option for closed doors to keep light out. The mod installs its own copy of this pack with these options and a Max preset; in this download they are off.

## 1.1.0 (2026-11-19)

- Steady exposure is the default in every preset, Standard included. Metered (Sundial's own) is under Post processing > Exposure.
- Glass no longer shifts the room or street behind it at shallow angles: it bends what is behind it only by its surface detail, like a window pane ("Thin glass", Texture, on).
- Black spots on grass and plants, where a world's light data is wrong, are gone wherever the sky is open above them.
- With [Shaders Companion](https://github.com/RinkyDinkyNooble/shaders-companion) 1.0.0: far water reflects the far shore instead of nearby trees, strips of water past grassy banks keep their mirror, far Distant Horizons water counts for the mirror, and far terrain no longer flickers through near terrain in reflections. The mod installs its own copy of this pack with its reflection options on in every preset, Potato included; in this download they are off (Reflection).
- With a mod's night vision goggles, Steady exposure no longer brightens the picture twice, and reflections of what is off screen get the goggles' light too.
- Metered exposure: low "Average exposure tendency" values no longer turn the screen white.
- "Distant wave smoothing" is off by default.
- The menu can click through every value of "Water wave scale", "Water wave height" and "Parallax depth" again.

## 1.0.30 Hotfix (2026-11-15)

- With [Shaders Companion](https://github.com/RinkyDinkyNooble/shaders-companion) 0.9.3: reflections on far water and large glass walls no longer flicker. A surface the mirror view newly takes over fades in instead of popping.
- Glass and other shiny surfaces indoors no longer show bright, flickering patches of daylight in their reflections.
- "Mirror view detail distance" fades between full and simpler detail instead of showing a line that moves with you.
- The Standard preset (the default) now uses Metered exposure, Sundial's own; the ABZA preset keeps Steady exposure with Night lift. To keep Steady outside the modpack, pick it under Post processing > Exposure.

## 1.0.29 (2026-11-14)

- Lit buildings no longer glare at night with Steady exposure. Nights, storms and caves get less of the exposure lift, so lamps and glowing blocks look closer to how they do by day, and the picture no longer keeps brightening through the second half of the night. New "Night lift" (Exposure), 0.55 by default; 1 is the old look. If you lowered "Average exposure strength" to tame nights, set it back to 0.60.

## 1.0.28 (2026-11-14)

- With [Shaders Companion](https://github.com/RinkyDinkyNooble/shaders-companion) 0.9.1: water and glass seen in a mirror look like the water and glass around you. Reflected water has its colour over the depth below it, its waves and the sky; reflected stained glass tints what lies behind it. "Water and glass in reflections" (Reflection), on by default.
- New "Mirror view detail distance" (Reflection; 48 blocks in Standard and ABZA, 16 in Potato, 64 in High, 128 in Ultra, 256 in Max): reflected surfaces farther away get simpler shadows and calm water, for frame rate.
- With Shaders Companion, ground under glass roofs stays dry in rain: no puddles or ripples where the rain itself stops. "Dry under glass roofs" (Weather), on by default.
- Water seen through glass is water again: the sea or a reef behind stained or tinted glass keeps its colour, waves and sky reflection.
- With Distant Horizons, far coasts seen through glass no longer show pale patches and bars along the waterline.
- With Shaders Companion, mirrors are ready as you turn to them, flat glass mirrors cost less, and mirrors cost less where they cover little of the screen.

## 1.0.23 (2026-11-11)

- With the new [Shaders Companion](https://github.com/RinkyDinkyNooble/shaders-companion) mod installed, water and stained or tinted glass work as mirrors: they show yourself, the mobs, chests and buildings behind you and Distant Horizons' far terrain, with the same light and shadows as the rest of the world. Other shiny surfaces reflect what isn't on screen too. Three options on the Reflection screen, all on by default: "Shaders Companion reflections", "Shaders Companion mirror view" and "Mirror view full lighting". Without the mod nothing changes.
- Far water no longer shimmers or breaks into fine stripes ("Distant wave smoothing", Texture > Water, on by default).
- Glass and other shiny surfaces in dark rooms no longer show an upside-down copy of the skyline that moves with your view.
- Indoors, reflections that can't see the sky are no longer black: they show a dim reflection of the room's own light. "Indoor reflection brightness" (Reflection) sets it; 0 is the old black.
- Sharper, steadier reflections of things close to you, from Sundial's own fixes since 1.2.0, and an optional "Reflection edge fade".
- New option "World-space reflections" (Reflection), off in every preset: without the mod, shiny surfaces can reflect nearby blocks that aren't on screen, and yourself while Player shadow is on. It costs frame rate and about 110 MB of video memory.
- The Max preset has cave adaptation like the other presets.

## 1.0.11 (2026-11-08)

- Outside the ABZA modpack, water and glass reflect a sun the size of Minecraft's own; before, the reflection was four times as wide.
- New Standard preset, the default: the old ABZA preset, for any modpack. The ABZA preset is now Standard with the new "ABZA modpack" option on, which makes Earth's water reflect the modpack's large square sun. High, Ultra and Max leave that option as it is.
- Ultra and Max now have depth of field (your hand and held item stay sharp).

## 1.0.10 (2026-11-06)

- No more white flash around your hand, tools and guns when they move.
- Ground that comes into view from behind moving things settles faster, with less sparkle.
- Slightly faster light shafts in shade with Water caustic or Coloured shadows on (High, Ultra and Max).

## 1.0.5 (2026-11-04)

- Stained glass, ice and other untinted translucent blocks no longer split diagonally next to solid blocks. Modded fluids with a grey tint or none no longer get the water look.
- The black static on vehicles you ride is gone, and ambient occlusion no longer leaves dark trails on vehicles and other entities. Small shading glitches can remain on a moving vehicle.

## 1.0.2 (2026-10-21)

- Turning on "Underground mode" no longer stops the shader from loading. If you turned it on in an earlier version, the shader failed to load after every settings change; it works now.
- Underground mode's menu text now says what it does: sunlight, sky light and shadows go off, and the sky is still drawn.

## 1.0.1 (2026-10-12)

- Glowing ores glow evenly next to other blocks: ore near edges and corners no longer loses its glow, and the stone around it no longer sparkles.

## 1.0.0 (2026-10-10)

First version, for the ABZA modpack: Minecraft 1.20.1, Forge 47 and Oculus 1.8.0. Based on Sundial Lite v1.2.0.

- Each of the modpack's worlds has its own sky, light and fog: Earth, the Moon, the orbits, Interloper, Cinder, Eden and Umbra.
- The sun, moon and planets Ad Astra draws light the world, and water reflects the sun's square shape.
- Planet fog in each biome's colour, Distant Horizons terrain included.
- Exposure modes Steady (default), Metered and Off; dark worlds stay dark.
- Glowing ores, vanilla and modded.
- Crease shading, an ambient occlusion switch, and optional ray-traced bounce light.
- Sunshine sheen on ground and grass.
- Half-resolution clouds and light shafts, and much lower floors for costly settings.
- Five presets: Potato, ABZA (default), High, Ultra and Max.
- Fixes for TaCZ optics, held glass and Distant Horizons block glow.
