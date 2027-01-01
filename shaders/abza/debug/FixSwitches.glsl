//
//  ABZA Shader: switches for corrections that change the picture, to compare it with and without each (test builds
//  only; menu: "Fixes to compare"). All are on by default. Where a correction is made, test its switch with #ifdef.
//  In a release each is defined as 1, which is no menu option, so a saved setting can't turn it off there.
//

#ifndef ABZA_FIX_SWITCHES_GLSL
#define ABZA_FIX_SWITCHES_GLSL

// Ambient occlusion of mobs and vehicles near the camera, and of the ground under them
#define FIX_MOB_SHADE 1
// That shade held to what this frame finds of it, so it follows a moving mob without a trail
#define FIX_SHADE_TRAIL 1
// Cloud shadows on surfaces lit for reflections only
#define FIX_REFLECTED_CLOUD_SHADOW 1
// Modded liquids' light dimmed by rain and storms
#define FIX_LIQUID_RAIN_LIGHT 1
// Shadows on far terrain toward and away from a low sun
#define FIX_LOW_SUN_FAR_SHADOW 1
// The white flash of creepers and primed TNT, and the red tint of hurt mobs
#define FIX_HIT_FLASH 1
// No shadow of the player's own body on their hand and what is in it, in first person
#define FIX_HELD_SHADOW 1
// The reflections on the hand and what it holds averaged over frames, at the hand's own place on screen
#define FIX_HAND_KEPT 1
// No sunlight through rock, where the shadow map lets some into caves
#define FIX_CAVE_SUN 1

// Tested here so Iris lists them as options
#ifdef FIX_MOB_SHADE
#endif
#ifdef FIX_SHADE_TRAIL
#endif
#ifdef FIX_REFLECTED_CLOUD_SHADOW
#endif
#ifdef FIX_LIQUID_RAIN_LIGHT
#endif
#ifdef FIX_LOW_SUN_FAR_SHADOW
#endif
#ifdef FIX_HIT_FLASH
#endif
#ifdef FIX_HELD_SHADOW
#endif
#ifdef FIX_HAND_KEPT
#endif
#ifdef FIX_CAVE_SUN
#endif

#endif
