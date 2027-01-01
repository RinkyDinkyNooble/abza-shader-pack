//
//  ABZA Shader: settings and per-world configuration
//

#define ABZA_SHADER v4_6_0_beta // [v4_6_0_beta]

#include "/abza/debug/FixSwitches.glsl"

// Shadow filtering
    #define SHADOW_EDGE_SOFTNESS 0.5 // [0.25 0.5 0.75 1.0 1.5 2.0]
    // #define SUBSURFACE_SCATTERING_FADE

// Shadow casters
    // #define SHADOW_ENTITIES
    #define SHADOW_PLAYER
    // #define SHADOW_BLOCK_ENTITIES

    // Tested here so Iris lists them as options; shaders.properties uses them
    #ifdef SHADOW_ENTITIES
    #endif
    #ifdef SHADOW_PLAYER
    #endif
    #ifdef SHADOW_BLOCK_ENTITIES
    #endif

// Glowing ores
    #define GLOWING_ORES
    #define GLOWING_ORE_STRENGTH 0.6 // [0.1 0.2 0.3 0.4 0.5 0.6 0.7 0.8 0.9 1.0]

// Sky
    // #define ABZA_MODPACK
    #define STAR_TEXTURE_BRIGHTNESS 25.0 // [2.0 5.0 10.0 15.0 20.0 25.0 30.0 40.0 50.0 75.0 100.0 150.0 200.0 300.0]
    #define STARS_BY_DAY 8.0 // [1.0 2.0 4.0 8.0 16.0 32.0]
    // #define STAR_TINTED_MOONLIGHT
    // #define SMOOTH_HORIZON

// Water
    // #define WATER_WAVE_FILTER
    // #define TRANSLUCENT_LIGHT_DITHER

// Liquids: lava's molten look (abza/liquids/Fluids.glsl), modded liquids from Shaders Companion's fluid table, drops on the lens
    // #define LAVA_LOOK
    #define LAVA_HEAT 1250.0 // [900.0 1000.0 1100.0 1200.0 1250.0 1300.0 1400.0 1500.0 1600.0 1800.0 2000.0 2400.0]
    #define LAVA_CRUST 0.5 // [0.0 0.1 0.2 0.3 0.4 0.5 0.6 0.7 0.8 0.9 1.0]
    #define LAVA_FLOW_SPEED 1.0 // [0.0 0.25 0.5 0.75 1.0 1.5 2.0 3.0]
    #define LAVA_TINT_R 1.0 // [0.0 0.1 0.2 0.3 0.4 0.5 0.6 0.7 0.8 0.9 1.0 1.2 1.4 1.6 1.8 2.0]
    #define LAVA_TINT_G 1.0 // [0.0 0.1 0.2 0.3 0.4 0.5 0.6 0.7 0.8 0.9 1.0 1.2 1.4 1.6 1.8 2.0]
    #define LAVA_TINT_B 1.0 // [0.0 0.1 0.2 0.3 0.4 0.5 0.6 0.7 0.8 0.9 1.0 1.2 1.4 1.6 1.8 2.0]
    // #define COMPANION_FLUIDS
    // #define LENS_DROPS
    #define LENS_DROPS_AMOUNT 1.0 // [0.25 0.5 0.75 1.0 1.5 2.0]
    #define LENS_DROPS_SIZE 1.0 // [0.5 0.75 1.0 1.25 1.5 2.0]
    #ifdef LAVA_LOOK
        #define ABZA_LAVA_FOG_COLOR (vec3(1.0, 0.05, 0.0) * vec3(LAVA_TINT_R, LAVA_TINT_G, LAVA_TINT_B))
    #else
        #define ABZA_LAVA_FOG_COLOR vec3(1.0, 0.05, 0.0)
    #endif

// Glass
    #define THIN_GLASS_REFRACTION
    // #define DEPTH_RELATIVE_REFRACTION

// Rain
    // #define COMPANION_RAIN_COVER
    // Composite14's option, for the world-space fog of rain and the far surfaces it hides (abza/sky/WorldAir.glsl,
    // abza/reflections/Reflections.glsl)
    #define RAIN_BLOOM_FOG_DENSITY 1.0 // [0.0 0.01 0.02 0.03 0.04 0.06 0.08 0.1 0.12 0.14 0.16 0.18 0.2 0.22 0.24 0.26 0.28 0.3 0.35 0.4 0.45 0.5 0.6 0.7 0.8 0.9 1.0 1.1 1.2 1.3 1.4 1.5 1.6 1.7 1.8 1.9 2.0 2.2 2.4 2.6 2.8 3.0 3.2 3.4 3.6 3.8 4.0 4.2 4.4 4.6 4.8 5.0 5.5 6.0 6.5 7.0 7.5 8.0 9.5 10.0 11.0 12.0 13.0 14.0 15.0 16.0 17.0 18.0 19.0 20.0 22.0 24.0 26.0 28.0 30.0 32.0 34.0 36.0 38.0 40.0 42.0 44.0 46.0 48.0 50.0 55.0 60.0 65.0 70.0 75.0 80.0 85.0 90.0 95.0 100.0]

// Clouds: every kind (blocky, realistic, the high thin layer, Shaders Companion's) drifts by the world's own time, so players
// see the same clouds in the same place. The Shaders Companion mod sets scWorldClock (seconds, above 0); without the mod
// it stays 0 and the clouds drift by this client's clock.
    // #define COMPANION_SYNCED_CLOUDS
    #ifdef COMPANION_SYNCED_CLOUDS
        uniform float scWorldClock;
        #define ABZA_CLOUD_TIME (scWorldClock > 0.0 ? scWorldClock : frameTimeCounter)
    #else
        #define ABZA_CLOUD_TIME frameTimeCounter
    #endif

// Closed doors keep light out: read by the Shaders Companion mod, which works out the light around closed doors
    // #define COMPANION_DOOR_LIGHT
    #ifdef COMPANION_DOOR_LIGHT
    #endif

// Far terrain: Shaders Companion's far terrain merged into the gbuffers (abza/far/FarTerrain.glsl, abza/far/FarMerge.glsl) and
// shaded through the LOD paths, only while Voxy draws no far terrain
    // #define COMPANION_FAR_TERRAIN
    // Far terrain's own shadows (the mod's far shadow map, abza/far/FarShadow.glsl); clouds' shadows on far terrain; light
    // shafts through far terrain and the volumetric light's march over it
    #define COMPANION_FAR_SHADOWS
    #define COMPANION_FAR_CLOUD_SHADOW
    #define COMPANION_FAR_LIGHT_SHAFTS
    #ifdef COMPANION_FAR_TERRAIN
        #ifndef VOXY
            #define ABZA_FAR_TERRAIN
            #ifndef LOD
                #define LOD
            #endif
            #ifdef COMPANION_FAR_SHADOWS
                #define ABZA_FAR_SHADOWS
            #endif
            #ifndef COMPANION_FAR_CLOUD_SHADOW
                #define ABZA_FAR_NO_CLOUD_SHADOW
            #endif
            #ifdef COMPANION_FAR_LIGHT_SHAFTS
                #define ABZA_FAR_LIGHT_SHAFTS
            #endif
        #endif
    #endif

// Reflections
    // #define COMPANION_REFLECTIONS
    // #define COMPANION_MIRROR
    // #define COMPANION_MIRROR_LIGHTING
    // #define COMPANION_REFLECTED_WATER
    // #define COMPANION_MATERIALS
    // #define COMPANION_HELD_ITEMS
    // #define COMPANION_ENTITY_MATERIALS
    // #define COMPANION_REFLECTIONS_ONLY
    #define HELD_ITEM_LOOK 0 // [0 1]
    // #define COMPANION_HELD_LIGHT
    #define COMPANION_MIRROR_DETAIL 48 // [0 16 32 48 64 96 128 192 256 512]
    #define COMPANION_MIRROR_PLANES 1 // [1 2 3 4]
    // #define WORLD_REFLECTIONS
    #define WORLD_REFLECTION_DISTANCE 48 // [16 24 32 48 64]
    #define INDOOR_REFLECTION 0.3 // [0.0 0.05 0.1 0.15 0.2 0.3 0.4 0.5 0.6 0.8 1.0]

// Ambient occlusion (VBAO and crease shading)
    #define AMBIENT_OCCLUSION
    // #define LATTICE_AMBIENT_OCCLUSION
    // #define HAND_AMBIENT_OCCLUSION

// Crease shading
    #define CREASE_SHADING_STRENGTH 1.0 // [0.0 0.25 0.5 0.75 1.0 1.25 1.5 2.0 2.5 3.0]
    #define CREASE_SHADING_RADIUS 1.5 // [0.5 0.75 1.0 1.25 1.5 2.0 2.5 3.0 4.0]
    #define CREASE_SHADING_DIRECT 0.5 // [0.0 0.1 0.2 0.3 0.4 0.5 0.6 0.7 0.8 0.9 1.0]

// Sunshine sheen
    #define SUN_SHEEN 2.0 // [0.0 0.25 0.5 0.75 1.0 1.5 2.0 3.0 4.0]
    #define SUN_SHEEN_FOCUS 0.45 // [0.2 0.25 0.3 0.35 0.4 0.45 0.5 0.6]
    #define PLANT_GLOW 2.0 // [0.0 0.5 1.0 1.5 2.0 3.0 4.0 6.0]
    #define SHADE_FILL 0.7 // [0.0 0.2 0.4 0.5 0.6 0.7 0.8 0.9 1.0 1.25 1.5]

// World-space fog (abza/sky/WorldFog.glsl): the mist of Earth and Eden from Shaders Companion's fog data, and the light of the
// air's haze and the planets' fog from where a ray passes instead of from where the camera stands
    // #define COMPANION_FOG
    // The fog carried by the mod's simulated air around the camera
    // #define COMPANION_FOG_FLOW

// Hot air that bends the picture (abza/sky/HeatShimmer.glsl), from Shaders Companion's heat: over lava, fire and hot machines,
// and in hot places
    // #define COMPANION_HEAT
    #define HEAT_BLOCKS_STRENGTH 1.0 // [0.0 0.25 0.5 0.75 1.0 1.25 1.5 2.0 2.5 3.0]
    #define HEAT_PLACES_STRENGTH 1.0 // [0.0 0.25 0.5 0.75 1.0 1.25 1.5 2.0 2.5 3.0]

// Lamps (abza/lighting/Lamps.glsl), from Shaders Companion: the beams of flashlights and gun lights in players' hands, the muzzle
// flashes of guns and other mods' lights, with shadows and in reflections. Nothing shows while none shines
    // #define COMPANION_LAMPS
    // The beams lit and shadowed by the sun's own code, their maps drawn in its shadow pass (abza/lighting/Beam.glsl)
    // #define COMPANION_LAMPS_SUN
    // Plants' shadows in the beams fall on all but plants, which are lit by maps without any (abza/lighting/LampData.glsl)
    // #define COMPANION_LAMPS_GROUND
    #define MUZZLE_FLASH_LIGHT 1.0 // [0.0 0.25 0.5 0.75 1.0 1.25 1.5 2.0 3.0]
    #ifdef COMPANION_LAMPS
        #define ABZA_LAMPS
        #ifdef COMPANION_LAMPS_GROUND
            #define ABZA_LAMPS_GROUND
        #endif
        #ifdef COMPANION_LAMPS_SUN
            #define ABZA_LAMPS_SUN
            // The sun's filters as the player has them, in worlds without a sun too (below)
            #ifdef PCSS
                #define ABZA_BEAM_SOFT
            #endif
            #ifdef SCREEN_SPACE_SHADOW
                #define ABZA_BEAM_ON_SCREEN
            #endif
        #endif
    #endif

// Planet fog
    #define PLANET_FOG
    #define PLANET_FOG_DENSITY 1.0 // [0.25 0.5 0.75 1.0 1.25 1.5 2.0 3.0 4.0]
    #define PLANET_FOG_BRIGHTNESS 1.0 // [0.25 0.5 0.75 1.0 1.25 1.5 2.0 3.0 4.0]
    #define PLANET_FOG_HEIGHT 1.0 // [0.5 0.75 1.0 1.5 2.0 3.0 4.0]

// Exposure
    #define EXPOSURE_MODE 1 // [0 1 2]
    #define STEADY_LOCAL_ADAPTATION 0.5 // [0.0 0.05 0.1 0.15 0.2 0.3 0.4 0.5 0.75 1.0]
    #define STEADY_NIGHT_LIFT 0.55 // [0.25 0.4 0.55 0.7 0.85 1.0]
    #define EXPOSURE_DARK_LIMIT 1.0 // [0.0 0.25 0.5 1.0 2.0 4.0 8.0]

// TAA style: 0 Sundial's (history weight cut by speed, clip to twice the standard deviation), 1 sharp (history weight by
// distance and off-centre sampling, tight clip; abza/temporal/Temporal.glsl, abza/temporal/TaaClip.glsl), 2 as 0, but the
// camera's turn alone doesn't cut the history weight, and thin lights keep their history through the frames that miss them
// (abza/temporal/ThinLights.glsl)
    #define TAA_STYLE 2 // [0 1 2]

#include "/abza/World.glsl"

#define ABZA_EXPOSURE_FLOOR (ABZA_DARK_FLOOR * EXPOSURE_DARK_LIMIT)

// Refraction through glass and other translucent blocks: true bends only by the surface's normal map (a thin pane, as
// water), false also by the face itself (a solid block)
#ifdef THIN_GLASS_REFRACTION
    #define ABZA_THIN_GLASS true
#else
    #define ABZA_THIN_GLASS false
#endif

// Airless worlds: no distance haze from air and no light shafts
#if ABZA_AIR == 0
    #undef ATMOSPHERE_SCATTERING_FOG
    #undef VOLUMETRIC_LIGHT
    #undef VOLUMETRIC_FOG
#endif

// Worlds without direct light: no shadow filtering
#if ABZA_DIRECT_LIGHT == 0
    #undef PCSS
    #undef SCREEN_SPACE_SHADOW
#endif

#ifdef COMPANION_FOG
    #ifdef ABZA_WORLD
        #define ABZA_WORLD_FOG
    #endif
#endif

// Nothing shimmers without any air: planets have some where there is fog
#ifdef COMPANION_HEAT
    #if ABZA_AIR == 1 || ABZA_FOG == 1
        #define ABZA_HEAT
    #endif
#endif

#ifdef PLANET_FOG
    #if ABZA_FOG == 1
        #define ABZA_PLANET_FOG 1
    #endif
#endif
