//
//  ABZA Shader: how far the wind moves a plant, handed from the gbuffers to the lamps' shadows (abza/lighting/Lamps.glsl): in
//  Shaders Companion's shadow maps every plant stands still; and, with ABZA_LAMPS_GROUND, what a plant is, as those take other
//  shadows. Terrain.vert gives both, Terrain.frag keeps them in colortex11's a, which is 0 on everything else but entities,
//  whose b is above 0. Needs settings/GlobalSettings.glsl
//

#ifndef ABZA_PLANT_SWAY_GLSL
#define ABZA_PLANT_SWAY_GLSL

#if defined ABZA_LAMPS && (defined PLANT_WAVE || defined ABZA_LAMPS_GROUND)
    #define ABZA_PLANT_SWAY

    // The ways Terrain.vert moves plants: grass by its height, leaves whole, vines along their wall alone
    #define ABZA_SWAY_GRASS 1
    #define ABZA_SWAY_LEAVES 2
    #define ABZA_SWAY_VINES 3

    // The strongest wave: its noise reaches 0.6, on two blocks of height
    const float abzaSwayMost = 1.25 * max(PLANT_WAVE_STRENGTH + PLANT_WAVE_RAIN_EXTRA_STRENGTH, 1e-3);

    #ifdef ABZA_LAMPS_GROUND
        // Added to the kind on plants (abzaGroundPlant, abza/materials/BlockIds.glsl), whether they sway or not
        #define ABZA_SWAY_GROUND 4
        // The bits of the wave's y, which moves plants a fifth as far as x
        #define ABZA_SWAY_BITS 5
    #else
        #define ABZA_SWAY_BITS 6
    #endif

    // 16 bits: the kind in 2, or 3 with ABZA_SWAY_GROUND, the wave's x in 8 and y in the rest
    float abzaPackSway(int kind, vec2 wave) {
        wave = round(clamp(wave / abzaSwayMost * 0.5 + 0.5, 0.0, 1.0) * vec2(254.0, float((1 << ABZA_SWAY_BITS) - 2)));
        return kind == 0 ? 0.0 : (float(kind) * float(256 << ABZA_SWAY_BITS) + wave.x * float(1 << ABZA_SWAY_BITS) + wave.y) / 65535.0;
    }

    #ifdef ABZA_LAMPS_GROUND
        // Whether the surface is a plant. entity: colortex11
        bool abzaSwayGround(vec4 entity) {
            return entity.z == 0.0 && int(round(entity.w * 65535.0)) >= ABZA_SWAY_GROUND << (8 + ABZA_SWAY_BITS);
        }
    #endif

    // How far the wind moved the surface, in world space; 0 on what it doesn't. entity: colortex11; normal: the surface's own
    vec3 abzaSwayOf(vec4 entity, vec3 normal) {
        int bits = int(round(entity.w * 65535.0));
        int kind = bits >> (8 + ABZA_SWAY_BITS);
        #ifdef ABZA_LAMPS_GROUND
            kind &= ABZA_SWAY_GROUND - 1;
        #endif
        if (kind == 0 || entity.z > 0.0) {
            return vec3(0.0);
        }
        vec2 wave = vec2(float((bits >> ABZA_SWAY_BITS) & 255), float(bits & ((1 << ABZA_SWAY_BITS) - 1)));
        wave = (wave / vec2(127.0, float((1 << (ABZA_SWAY_BITS - 1)) - 1)) - 1.0) * abzaSwayMost;
        if (kind == ABZA_SWAY_GRASS) {
            return -vec3(wave.x * vec2(0.1, 0.05) + wave.y * vec2(0.02, 0.02), 0.0).xzy;
        }
        vec3 sway = wave.x * vec3(0.1, 0.04, 0.07) + wave.y * vec3(0.02, 0.01, 0.02);
        return -sway * (kind == ABZA_SWAY_VINES ? clamp(1.0 - abs(normal), 0.0, 1.0) : vec3(1.0));
    }
#endif

#endif
