//
//  ABZA Shader: where rain reaches, from Shaders Companion's rain cover (the mod's API.md, "Rain cover"):
//  Minecraft's rain heightmap around the camera, so surfaces under glass and other see-through roofs stay dry. Without
//  the mod, the sky-light estimate alone decides. The same heightmap repairs sky light under open sky. Points are
//  relative to the camera; their columns are counted from cameraPositionInt.
//

#ifndef ABZA_RAIN_COVER_GLSL
#define ABZA_RAIN_COVER_GLSL

uniform sampler2D scRainCover;

#include "/abza/WorldPlace.glsl"
#include "/abza/CompanionLink.glsl"

// True when the mod writes the rain cover (without it, Oculus binds the 16 x 16 missing texture)
bool abzaRainCoverReady() {
    return textureSize(scRainCover, 0) == ivec2(512, 513)
        && abzaLinked(vec2(texelFetch(scRainCover, ivec2(0, 512), 0).r, texelFetch(scRainCover, ivec2(1, 512), 0).r), ABZA_SC_MAGIC, ABZA_SC_RAIN_COVER_PROTOCOL);
}

// World Y over the highest block of a column that stops rain; false when the column isn't loaded
bool abzaRainColumnTop(ivec2 column, out int top) {
    float texel = texelFetch(scRainCover, column & 511, 0).r;
    int v = int(texel);
    int tag = ((column.x >> 9) & 15) | (((column.y >> 9) & 15) << 4);
    top = (v & 4095) - 2048;
    return texel >= 0.0 && (v >> 12) == tag;
}

// 1 where rain reaches a block column's surfaces at height y, 0 below its roof; unknown when the column isn't loaded
float abzaRainColumnOpen(ivec2 column, float y, float unknown) {
    int top;
    return abzaRainColumnTop(column, top) ? step(float(top) - 0.5, y) : unknown;
}

// A point relative to the camera pushed off the surface along its world-space normal, relative to cameraPositionInt
vec3 abzaRainProbe(vec3 pos, vec3 worldNormal) {
    return pos + cameraPositionFract + worldNormal * 0.05;
}

// Share of the four nearest columns open above a point pushed off the surface along its world-space normal (bilinear),
// so side faces read the column in front of them
float abzaRainColumnsOpen(vec3 pos, vec3 worldNormal, float unknown) {
    vec3 p = abzaRainProbe(pos, worldNormal);
    vec2 cell = p.xz - 0.5;
    ivec2 base = ivec2(floor(cell));
    vec2 f = cell - vec2(base);
    base += cameraPositionInt.xz;
    float y = p.y + float(cameraPositionInt.y);
    return mix(
        mix(abzaRainColumnOpen(base, y, unknown), abzaRainColumnOpen(base + ivec2(1, 0), y, unknown), f.x),
        mix(abzaRainColumnOpen(base + ivec2(0, 1), y, unknown), abzaRainColumnOpen(base + ivec2(1, 1), y, unknown), f.x),
        f.y);
}

// Whether the column a point pushed off the surface along its world-space normal lies in is open above it: side faces
// read the column in front of them, and nothing reads a neighbouring column (a closed door's inside face, 3/16 of a
// block from the open column outside it, would take part of its sky)
float abzaRainColumnOpenAt(vec3 pos, vec3 worldNormal, float unknown) {
    vec3 p = abzaRainProbe(pos, worldNormal);
    return abzaRainColumnOpen(ivec2(floor(p.xz)) + cameraPositionInt.xz, p.y + float(cameraPositionInt.y), unknown);
}

// How much rain reaches a surface: the sky-light estimate (outdoor, 0 to 1), times the share of the rain heightmap's
// columns around the point that are open above it. Unknown columns count as open.
float abzaRainOutdoor(float outdoor, vec3 pos, vec3 worldNormal) {
    #ifdef COMPANION_RAIN_COVER
        if (outdoor > 0.0 && abzaRainCoverReady()) {
            outdoor *= abzaRainColumnsOpen(pos, worldNormal, 1.0);
        }
    #endif
    return outdoor;
}

// Sky light (0 to 1) raised to full where the column above the surface is open: Minecraft's sky light is 15 at every
// block above the rain heightmap. Unknown columns count as closed; unchanged in worlds without sky light.
#if ABZA_SKYLIGHT == 1
    uniform bool hasSkylight;
#endif

float abzaOpenSkyLight(float skyLight, vec3 pos, vec3 worldNormal) {
    #if ABZA_SKYLIGHT == 1
        if (skyLight < 1.0 && hasSkylight && abzaRainCoverReady()) {
            skyLight = max(skyLight, abzaRainColumnOpenAt(pos, worldNormal, 0.0));
        }
    #endif
    return skyLight;
}

#endif
