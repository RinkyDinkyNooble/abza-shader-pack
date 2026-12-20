//
//  ABZA Shader: the fog over a stretch of a ray in the air, for what lies before the first surface (Composite5), behind glass
//  (Composite5) and in reflections (Composite0): the world's fog (abza/sky/WorldFog.glsl, abza/sky/WorldAir.glsl) where the mod
//  keeps it for this dimension, else Sundial's haze, the planets' fog and what blindness swallows. Needs skyColorUp and
//  libs/Atmosphere.glsl.
//

#ifndef ABZA_AIR_FOG_GLSL
#define ABZA_AIR_FOG_GLSL

#ifdef ABZA_PLANET_FOG
    #include "/abza/sky/Fog.glsl"
#endif
#define ABZA_WF_BRIEF
#include "/abza/sky/WorldFog.glsl"
#include "/abza/sky/WorldAir.glsl"

// A stretch of a ray: where it starts (relative to the camera), its direction, its length in blocks and whether it ends in the
// sky. skyLight (0 to 1): the sky light on the fog that isn't the world's. air (0 to 1): how much outside air reaches the start,
// for the world's fog. clouds: their share of the pixel and their mean distance from the start
struct AbzaAirStretch {
    vec3 start;
    vec3 dir;
    float blocks;
    bool toSky;
    float skyLight;
    float air;
    vec2 clouds;
};

// Sundial's haze and the planets' fog by the sky light where the camera or the surface is, in the camera's weather
vec3 abzaPlainAirFog(vec3 color, AbzaAirStretch s) {
    #if defined ATMOSPHERE_SCATTERING_FOG && defined SHADOW_AND_SKY
        // (thicker in rain)
        float depth = s.toSky ? ABZA_HAZE_SKY : s.blocks * (1.0 + RF_GROUND_EXTRA_DENSITY * 3.0 * weatherStrength);
        color = solidAtmosphereScattering(color, s.dir, skyColorUp, depth, s.skyLight, weatherStrength, rainyMieBeta);
    #endif
    float blocks = s.toSky ? ABZA_SKY_BLOCKS : s.blocks;
    #ifdef ABZA_PLANET_FOG
        // (thinner in caves)
        float light = ABZA_SKYLIGHT == 0 ? 1.0 : s.skyLight;
        color = abzaPlanetFog(color, s.start, s.dir, blocks, 0.25 + 0.75 * light, light, skyColorUp, weatherStrength, vec2(0.0));
    #endif
    return color * airAbsorption(blocks);
}

// All fog over a stretch that no march covers, over a colour; noise 0 to 1
vec3 abzaAirFog(vec3 color, AbzaAirStretch s, float noise) {
    #ifdef ABZA_WORLD_FOG
        if (abzaWorldFogStart()) {
            return abzaWorldFogBrief(color, s.start, s.dir, s.blocks, s.toSky, s.air, s.clouds, noise);
        }
    #endif
    return abzaPlainAirFog(color, s);
}

// The haze and the planets' fog before the first surface, over which the march's fog and light go (abza/sky/VolumetricLight.glsl).
// endLight: the sky light of that surface
vec3 abzaEyeAirFog(vec3 color, AbzaAirStretch s, float endLight) {
    #ifdef ABZA_WORLD_FOG
        if (abzaWorldFogStart()) {
            float seen = abzaWorldFogSeenLength(s.toSky ? ABZA_HAZE_SKY : s.blocks, s.clouds);
            float open = abzaWorldFogOpenAir(s.start, s.dir, seen, s.toSky ? 1.0 : mix(endLight, 1.0, s.clouds.x), s.air);
            return abzaWorldEyeFog(color, s.start, s.dir, s.blocks, s.toSky, open, s.clouds);
        }
    #endif
    return abzaPlainAirFog(color, s);
}

#endif
