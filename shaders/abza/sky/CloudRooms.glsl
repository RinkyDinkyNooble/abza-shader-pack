//
//  ABZA Shader: rooms, halls and caves stay clear of Shaders Companion's clouds: how much of a ray is outside air, the share
//  of it that the march (abza/sky/CompanionClouds.glsl) has clouds in
//
//  Near the camera the mod knows the blocks. The fog's near field says how much outside air each one gets; where the mod
//  keeps no fog, a point is indoors under a roof (the rain cover), unless the roof is a tree's crown (the lattice). Farther
//  out only the heights of the roofs are known, and a crown has one like a house: there a ray stays indoors, if it is when it
//  gets there, as long as it has a roof over it, and outside if it is outside. So whoever stands in a room sees it clear to
//  its end, and a room looked into from outside is clear within the blocks known.
//

#ifndef ABZA_CLOUD_ROOMS_GLSL
#define ABZA_CLOUD_ROOMS_GLSL

#ifdef ABZA_FOG_KEPT
    #include "/abza/sky/NearAir.glsl"
#endif
#include "/abza/liquids/RainCover.glsl"
#include "/abza/lattice/Lattice.glsl"

// The stretches of a ray, looked at once each: stretch i ends ABZA_CC_AIR_START * (exp(ABZA_CC_AIR_GROWTH * (i + 1)) - 1) blocks
// from the camera, the last one about as far out as the rain cover reaches
#define ABZA_CC_AIR_STRETCHES 26
#define ABZA_CC_AIR_START 4.0
#define ABZA_CC_AIR_GROWTH 0.159
#define ABZA_CC_AIR_REACH 246.0
// Clouds that begin farther off than this (blocks) have rooms before them only if the camera is in one
#define ABZA_CC_AIR_NEAR 47.0
// The last blocks of what is known go over to what the roofs alone say
#define ABZA_CC_AIR_FADE 9.0
// The near field's outside air from which clouds come in, all of them at 1: a block through an open window, four into a wide
// cave's mouth
#define ABZA_CC_AIR_LEAST 0.75
// The sky light under a tree's crown up to which it is as dark as a room, and from which it is open air
#define ABZA_CC_CROWN_DARK 0.2
#define ABZA_CC_CROWN_LIT 0.5
// About the blocks without a roof over them after which a ray counts as outside for good
#define ABZA_CC_AIR_LEFT 8.0

// Blocks of outside air on the ray from the camera to the end of each stretch; how many stretches were looked at and where
// the last of them ends, all outside past it; how far the ray has no outside air at all; whether any of it isn't outside
float abzaCCAir[ABZA_CC_AIR_STRETCHES + 1];
int abzaCCAirCount = 0;
float abzaCCAirEnd = 0.0;
float abzaCCAirFrom = 0.0;
bool abzaCCRooms = false;

// Whether a block has a roof over it, and World Y over that roof
bool abzaCCRoofed(ivec3 block, out int top) {
    return abzaRainColumnTop(block.xz, top) && block.y < top;
}

// The outside air of a block under a roof (World Y over it): none, but under leaves by the light they let through. Leaves are
// see-through blocks that take some of the light: glass takes none
float abzaCCUnderRoof(ivec3 block, int top) {
    uint roof = abzaLatticeCell(ivec3(block.x, top - 1, block.z));
    uint light = roof >> 4 & 15u;
    if ((roof & ABZA_LATTICE_SEE_THROUGH) == 0u || light == 0u || light == 15u) {
        return 0.0;
    }
    return smoothstep(ABZA_CC_CROWN_DARK, ABZA_CC_CROWN_LIT, float(abzaLatticeCell(block) >> 4 & 15u) / 15.0);
}

// Looks up the outside air along a ray on which clouds may be between start and end, once in every stretch, at the march's
// offset
void abzaCCFindAir(vec3 origin, vec3 dir, float start, float end, float offset) {
    int top;
    bool roofs = start < ABZA_CC_AIR_REACH && abzaRainCoverReady();
    if (start > ABZA_CC_AIR_NEAR && !(roofs && abzaCCRoofed(cameraPositionInt, top))) {
        return;
    }
    bool field = false;
    float width = 0.0;
    #ifdef ABZA_FOG_KEPT
        if (abzaFogKeptOn()) {
            abzaNearWidth = abzaFogKeptInfo[0].w;
            width = abzaNearWidth;
            field = width > 0.0;
        }
    #endif
    if (!field && roofs && abzaLatticeStart()) {
        width = float(abzaLatticeSize.x);
    }
    float reach = abzaWindowReach(width);
    abzaCCAir[0] = 0.0;
    float indoors = 0.0;
    for (int i = 0; i < ABZA_CC_AIR_STRETCHES && abzaCCAirEnd < end; i++) {
        float from = abzaCCAirEnd;
        float to = ABZA_CC_AIR_START * (exp(ABZA_CC_AIR_GROWTH * float(i + 1)) - 1.0);
        vec3 pos = origin + dir * mix(from, min(to, end), offset);
        vec3 away = abs(pos);
        float known = clamp((reach - max(away.x, max(away.y, away.z))) / ABZA_CC_AIR_FADE, 0.0, 1.0);
        if (known <= 0.0 && indoors < 0.01) {
            break;
        }
        // (of a column up to half a block away, so a roof's outline doesn't show in the clouds under it)
        vec2 aside = fract(offset * vec2(7.0, 11.0) + float(i) * vec2(0.7548776, 0.5698403)) - 0.5;
        ivec3 block = ivec3(floor(pos + cameraPositionFract + vec3(aside, 0.0).xzy)) + cameraPositionInt;
        bool roofed = roofs && (known < 1.0 || !field) && abzaCCRoofed(block, top);
        float outside = roofed ? 1.0 - indoors : 1.0;
        indoors *= roofed ? 1.0 : exp((from - to) / ABZA_CC_AIR_LEFT);
        if (known > 0.0) {
            float air = roofed ? abzaCCUnderRoof(block, top) : 1.0;
            #ifdef ABZA_FOG_KEPT
                if (field) {
                    air = smoothstep(ABZA_CC_AIR_LEAST, 1.0, abzaNearOutside(abzaNearCoord(pos)));
                }
            #endif
            outside = mix(outside, air, known);
            indoors = mix(indoors, 1.0 - air, known);
        }
        abzaCCRooms = abzaCCRooms || outside < 1.0;
        abzaCCAirFrom = outside < 0.01 && abzaCCAirFrom == from ? to : abzaCCAirFrom;
        abzaCCAir[i + 1] = abzaCCAir[i] + outside * (to - from);
        abzaCCAirCount = i + 1;
        abzaCCAirEnd = to;
    }
}

// Blocks of outside air from the camera to a distance on the ray
float abzaCCAirTo(float t) {
    if (t >= abzaCCAirEnd) {
        return abzaCCAir[abzaCCAirCount] + t - abzaCCAirEnd;
    }
    float at = log(t / ABZA_CC_AIR_START + 1.0) / ABZA_CC_AIR_GROWTH;
    int i = min(int(at), abzaCCAirCount - 1);
    return mix(abzaCCAir[i], abzaCCAir[i + 1], at - float(i));
}

// The blocks of outside air in a step of the march, so many blocks long up to clear; t, its middle, moves to the middle of that
// air where there is some
float abzaCCStepAir(float clear, float stepLength, inout float t) {
    // (in the step's halves)
    float middle = abzaCCAirTo(t);
    vec2 air = vec2(middle - abzaCCAirTo(clear - stepLength), abzaCCAirTo(clear) - middle);
    float outside = air.x + air.y;
    t += outside < 0.01 * stepLength ? 0.0 : 0.25 * stepLength * (air.y - air.x) / outside;
    return outside;
}

#endif
