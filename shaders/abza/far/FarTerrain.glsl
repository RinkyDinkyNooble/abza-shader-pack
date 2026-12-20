//
//  ABZA Shader: Shaders Companion's far terrain (the mod's API.md, "Far terrain", far protocol 1): its depth and info
//  textures and the far case of the LOD helpers (libs/GbufferData.glsl). The far layers hold this frame's far terrain
//  only when the info texture says so; otherwise every helper answers as if there were no LOD (projections the
//  gbuffers', depths 1, the range the chunk terrain's).
//

#ifndef ABZA_FAR_TERRAIN_GLSL
#define ABZA_FAR_TERRAIN_GLSL

#include "/abza/CompanionLink.glsl"

// far_depth: r the opaque surface's depth, g the translucent surface's in front of it, 1 where there is none
uniform sampler2D scFarDepth;
// far_info (far_info_still without TAA), 12 x 1: (magic, protocol, drawn, frame), (near, far, range, chunk radius),
// (projection [0].x, [1].y, jitter), (width, height), then the far shadow map's (abza/far/FarShadow.glsl)
uniform sampler2D scFarInfo;

// abzaFarDrawn's answer once read (1 or 0), -1 before
int abzaFarDrawnRead = -1;

// Whether this frame's far layers hold far terrain at the screen's size (without the mod the info texture is the
// missing texture); the info texture is read on the first call only
bool abzaFarDrawn() {
    if (abzaFarDrawnRead < 0) {
        vec4 header = texelFetch(scFarInfo, ivec2(0, 0), 0);
        vec2 size = texelFetch(scFarInfo, ivec2(3, 0), 0).xy;
        abzaFarDrawnRead = int(abzaLinked(header.xy, ABZA_SC_MAGIC, ABZA_SC_FAR_PROTOCOL) && header.z == 1.0 && size == screenSize);
    }
    return abzaFarDrawnRead == 1;
}

// The far layers' depth mapping: its near and far plane in blocks
vec2 abzaFarPlanes() {
    return texelFetch(scFarInfo, ivec2(1, 0), 0).xy;
}

// How far the far terrain reaches (blocks from the camera), the chunk terrain's far plane when not drawn
float abzaFarRange() {
    return abzaFarDrawn() ? max(texelFetch(scFarInfo, ivec2(1, 0), 0).z, far) : far;
}

// Whether a point relative to the camera lies past the chunk terrain, where the far terrain is drawn: from 0, a chunk inside
// the edge, to 1 at the edge and beyond (a cylinder: far_info's chunk radius, horizontally and vertically). 0 when not drawn
float abzaPastChunks(vec3 worldPos) {
    if (!abzaFarDrawn()) {
        return 0.0;
    }
    float radius = texelFetch(scFarInfo, ivec2(1, 0), 0).w;
    return smoothstep(radius - 16.0, radius, max(length(worldPos.xz), abs(worldPos.y)));
}

// The far layers' depth mapping as a projection holds it, [2].z and [3].z. Written into a local matrix where it is needed: NVIDIA's
// compiler lost what a function wrote into a matrix it was given as a parameter
vec2 abzaFarMapping() {
    vec2 planes = abzaFarPlanes();
    return vec2(-(planes.y + planes.x), -2.0 * planes.y * planes.x) / (planes.y - planes.x);
}

mat4 abzaFarProjection() {
    mat4 projection = gbufferProjection;
    if (abzaFarDrawn()) {
        vec2 mapping = abzaFarMapping();
        projection[2].z = mapping.x;
        projection[3].z = mapping.y;
    }
    return projection;
}

mat4 abzaFarProjectionInverse() {
    mat4 inverse = gbufferProjectionInverse;
    if (abzaFarDrawn()) {
        vec2 planes = abzaFarPlanes();
        inverse[2].w = -(planes.y - planes.x) / (2.0 * planes.y * planes.x);
        inverse[3].w = (planes.y + planes.x) / (2.0 * planes.y * planes.x);
    }
    return inverse;
}

// Last frame's projection with this frame's depth mapping (the far layers' planes change only with the render distance)
mat4 abzaFarPreviousProjection() {
    mat4 projection = gbufferPreviousProjection;
    if (abzaFarDrawn()) {
        vec2 mapping = abzaFarMapping();
        projection[2].z = mapping.x;
        projection[3].z = mapping.y;
    }
    return projection;
}

// The far layers' texel under a screen texel. They fill their textures also where the Super Resolution mod has the pack
// draw into a part of the screen's
ivec2 abzaFarLayerTexel(ivec2 texel) {
    #if SR_ENABLE
        return ivec2((vec2(texel) + 0.5) * upscaleRatio);
    #else
        return texel;
    #endif
}

// The opaque (x) and translucent (y) far depth at a screen coordinate, 1 where nothing far was drawn
vec2 abzaFarDepths(vec2 coord) {
    #if SR_ENABLE
        coord *= upscaleRatio;
    #endif
    return abzaFarDrawn() ? textureLod(scFarDepth, coord, 0.0).rg : vec2(1.0);
}

float abzaFarDepthSolid(vec2 coord) {
    return abzaFarDepths(coord).x;
}

// The nearest far surface, water and glass included
float abzaFarDepthNearest(vec2 coord) {
    vec2 depths = abzaFarDepths(coord);
    return min(depths.x, depths.y);
}

// The nearest far surface at the four texels around a coordinate, in textureGather's order (fetched one by one: programs
// from GLSL 3.3 include this too)
vec4 abzaFarGatherNearest(vec2 coord) {
    if (!abzaFarDrawn()) {
        return vec4(1.0);
    }
    ivec2 base = ivec2(floor(coord * screenSize - 0.5));
    ivec2 last = ivec2(screenSize * screenEdge) - 1;
    vec2 d0 = texelFetch(scFarDepth, abzaFarLayerTexel(clamp(base + ivec2(0, 1), ivec2(0), last)), 0).rg;
    vec2 d1 = texelFetch(scFarDepth, abzaFarLayerTexel(clamp(base + ivec2(1, 1), ivec2(0), last)), 0).rg;
    vec2 d2 = texelFetch(scFarDepth, abzaFarLayerTexel(clamp(base + ivec2(1, 0), ivec2(0), last)), 0).rg;
    vec2 d3 = texelFetch(scFarDepth, abzaFarLayerTexel(clamp(base, ivec2(0), last)), 0).rg;
    return vec4(min(d0.x, d0.y), min(d1.x, d1.y), min(d2.x, d2.y), min(d3.x, d3.y));
}

#endif
