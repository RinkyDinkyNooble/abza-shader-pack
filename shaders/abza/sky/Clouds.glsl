//
//  ABZA Shader: clouds per world (none in worlds without clouds), cloud quality, the height the cloud light's march needs
//  the sun or moon above, and the switches for half-resolution clouds, Shaders Companion's clouds and their reuse in
//  reflections
//

#include "/abza/World.glsl"

// Lowest height of the sun or moon (world-space Y of its direction) that still lights any part of the realistic cloud layer
// (its top at CLOUD_REALISTIC_HEIGHT + CLOUD_REALISTIC_THICKNESS + 500 above the planet's surface, as libs/Cloud.glsl
// places it). Below it the planet blocks the light at every cloud sample (atmosphereAbsorptionGround is 0), with a margin
// for clouds up to 50 km away.
#define ABZA_CLOUD_LIGHT_HORIZON (-sqrt(2.0 * (CLOUD_REALISTIC_HEIGHT + CLOUD_REALISTIC_THICKNESS + 500.0) / earthRadius) - 0.01)

// How finely realistic clouds and Shaders Companion's are computed: Low, Medium, High, Very high, Extreme
#define CLOUD_QUALITY 1 // [0 1 2 3 4]

// What a level sets: steps through the clouds (both kinds); for Shaders Companion's (abza/sky/CompanionClouds.glsl) light
// taps toward the sun or moon per sample, how much longer the stretch each stands for is than the last one's and how many
// take the cover at the sample, halvings to find a cloud's edge, and the first short step in it (blocks) with how much
// longer each next one is
#if CLOUD_QUALITY == 0
    #define ABZA_CLOUD_STEPS 12
    #define ABZA_CLOUD_LIGHT_TAPS 3
    #define ABZA_CLOUD_LIGHT_GROWTH 2.0
    #define ABZA_CLOUD_LIGHT_NEAR 3
    #define ABZA_CLOUD_EDGE_STEPS 3
    #define ABZA_CLOUD_FINE_STEP 8.0
    #define ABZA_CLOUD_FINE_GROWTH 2.0
#elif CLOUD_QUALITY == 1
    #define ABZA_CLOUD_STEPS 16
    #define ABZA_CLOUD_LIGHT_TAPS 5
    #define ABZA_CLOUD_LIGHT_GROWTH 2.0
    #define ABZA_CLOUD_LIGHT_NEAR 3
    #define ABZA_CLOUD_EDGE_STEPS 4
    #define ABZA_CLOUD_FINE_STEP 6.0
    #define ABZA_CLOUD_FINE_GROWTH 1.7
#elif CLOUD_QUALITY == 2
    #define ABZA_CLOUD_STEPS 22
    #define ABZA_CLOUD_LIGHT_TAPS 5
    #define ABZA_CLOUD_LIGHT_GROWTH 2.0
    #define ABZA_CLOUD_LIGHT_NEAR 3
    #define ABZA_CLOUD_EDGE_STEPS 4
    #define ABZA_CLOUD_FINE_STEP 5.0
    #define ABZA_CLOUD_FINE_GROWTH 1.5
#elif CLOUD_QUALITY == 3
    #define ABZA_CLOUD_STEPS 30
    #define ABZA_CLOUD_LIGHT_TAPS 6
    #define ABZA_CLOUD_LIGHT_GROWTH 1.67
    #define ABZA_CLOUD_LIGHT_NEAR 4
    #define ABZA_CLOUD_EDGE_STEPS 5
    #define ABZA_CLOUD_FINE_STEP 4.0
    #define ABZA_CLOUD_FINE_GROWTH 1.4
#else
    #define ABZA_CLOUD_STEPS 46
    #define ABZA_CLOUD_LIGHT_TAPS 7
    #define ABZA_CLOUD_LIGHT_GROWTH 1.487
    #define ABZA_CLOUD_LIGHT_NEAR 4
    #define ABZA_CLOUD_EDGE_STEPS 6
    #define ABZA_CLOUD_FINE_STEP 3.0
    #define ABZA_CLOUD_FINE_GROWTH 1.3
#endif

// The sample options of the Realistic cloud quality screen, where set (not 0), go before the level's. More light samples
// reach deeper into the realistic clouds and darken them, so every level has the same 5 there. Reflections of the sky off
// screen (CLOUD_IN_REFLECTION, defined in Composite0.comp) stay at Medium's steps.
#if CLOUD_REALISTIC_HQ_SAMPLES > 0
    #undef ABZA_CLOUD_STEPS
    #define ABZA_CLOUD_STEPS CLOUD_REALISTIC_HQ_SAMPLES
#else
    #undef CLOUD_REALISTIC_HQ_SAMPLES
    #if defined CLOUD_IN_REFLECTION && CLOUD_QUALITY > 1
        #define CLOUD_REALISTIC_HQ_SAMPLES 16
    #else
        #define CLOUD_REALISTIC_HQ_SAMPLES ABZA_CLOUD_STEPS
    #endif
#endif
#if CLOUD_REALISTIC_SHADOWLIGHT_SAMPLES > 0
    #undef ABZA_CLOUD_LIGHT_TAPS
    #define ABZA_CLOUD_LIGHT_TAPS CLOUD_REALISTIC_SHADOWLIGHT_SAMPLES
    #undef ABZA_CLOUD_LIGHT_GROWTH
    #define ABZA_CLOUD_LIGHT_GROWTH 2.0
    #undef ABZA_CLOUD_LIGHT_NEAR
    #define ABZA_CLOUD_LIGHT_NEAR 3
#else
    #undef CLOUD_REALISTIC_SHADOWLIGHT_SAMPLES
    #define CLOUD_REALISTIC_SHADOWLIGHT_SAMPLES 5
#endif

#if ABZA_CLOUDS == 0
    #undef CLOUD_TYPE
    #define CLOUD_TYPE 0
    #undef PLANE_CLOUD
#endif

// The share of a cloud (its mean and first-hit distances) in front of a distance: a cloud evenly dense from its first hit on
// ends about twice as far behind it as its mean
float abzaCloudShare(vec2 depths, float surface) {
    return clamp((surface - depths.y) / max(2.0 * (depths.x - depths.y), 1.0), 0.0, 1.0);
}

// Realistic clouds computed at half resolution (deferred13) and blended in at full resolution (composite4), in ABZA's world folders
#define CLOUD_HALF_RES

#ifdef CLOUD_HALF_RES
    #if CLOUD_TYPE == 2 && defined ABZA_WORLD
        #define ABZA_HALF_RES_CLOUDS
    #endif
#endif

// Shaders Companion's clouds (abza/sky/CompanionClouds.glsl) in place of the realistic clouds while the mod writes them
// #define COMPANION_CLOUDS

// Shaders Companion's clouds around the camera in an image for reflections of the sky (abza/sky/CloudSky.glsl), in every
// dimension with a sky: the mod's cloud config may name any
#ifdef COMPANION_CLOUDS
    #if CLOUD_TYPE == 2
        #define ABZA_CLOUD_SKY
    #endif
#endif

// Reflections that reach the sky take the half-resolution clouds where the reflected direction is on screen (Composite0.comp)
#define REFLECTION_SKY_REUSE

#ifdef REFLECTION_SKY_REUSE
    #ifdef ABZA_HALF_RES_CLOUDS
        #define ABZA_REFLECTED_HALF_RES_CLOUDS
    #endif
#endif
