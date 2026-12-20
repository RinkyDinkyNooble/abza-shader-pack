//
//  ABZA Shader: the half-resolution volumetric light's images (composite5_a marches, composite5_b blends with the frames
//  before, composite5 reads)
//

#ifndef ABZA_VOLUMETRIC_BUFFERS_GLSL
#define ABZA_VOLUMETRIC_BUFFERS_GLSL

// Images (shaders.properties), half the screen size, two sets used in turn by frame parity:
// abzaVL: light scattered toward the camera (rgb), fog transmittance (a); abzaVLInfo: march length (r), frame tag (g), with
// the world-space fog on the mean distance and the cover of the clouds along the ray (b, a)
uniform sampler2D abzaVLTex0;
uniform sampler2D abzaVLTex1;
uniform sampler2D abzaVLInfoTex0;
uniform sampler2D abzaVLInfoTex1;

// (abzaFrameTag)
float abzaVLFrameTag(int frame) {
    return float(frame & 1023);
}

// Two march lengths count as the same surface when they differ by less than this share of the longer one
float abzaVLLengthMatch(float a, float b) {
    return float(abs(a - b) <= 0.1 * max(a, b) + 0.25);
}

vec4 abzaVLFetch(ivec2 texel, bool current) {
    if (((frameCounter & 1) == 0) == current) {
        return texelFetch(abzaVLTex0, texel, 0);
    }
    return texelFetch(abzaVLTex1, texel, 0);
}

vec4 abzaVLInfoFetch(ivec2 texel, bool current) {
    if (((frameCounter & 1) == 0) == current) {
        return texelFetch(abzaVLInfoTex0, texel, 0);
    }
    return texelFetch(abzaVLInfoTex1, texel, 0);
}

#if defined ABZA_VL_PASS || defined ABZA_VL_RESOLVE
    layout(rgba16f) uniform writeonly image2D abzaVL0;
    layout(rgba16f) uniform writeonly image2D abzaVL1;
    #ifdef COMPANION_FOG
        layout(rgba16f) uniform writeonly image2D abzaVLInfo0;
        layout(rgba16f) uniform writeonly image2D abzaVLInfo1;
    #else
        layout(rg16f) uniform writeonly image2D abzaVLInfo0;
        layout(rg16f) uniform writeonly image2D abzaVLInfo1;
    #endif

    // This frame's march alone: its light and transmittance as abzaVL's, its march length and the mean distance its light
    // comes from (blocks), two half floats a channel
    layout(rgba32ui) uniform writeonly uimage2D abzaVLRaw;
    uniform usampler2D abzaVLRawTex;

    void abzaVLStoreRaw(ivec2 texel, vec4 light, float marchLength, float meanDistance) {
        imageStore(abzaVLRaw, texel, uvec4(packHalf2x16(light.rg), packHalf2x16(light.ba), packHalf2x16(vec2(marchLength, meanDistance)), 0u));
    }

    vec4 abzaVLFetchRaw(ivec2 texel, out vec2 distances) {
        uvec4 raw = texelFetch(abzaVLRawTex, texel, 0);
        distances = unpackHalf2x16(raw.z);
        return vec4(unpackHalf2x16(raw.x), unpackHalf2x16(raw.y));
    }

    void abzaVLStore(ivec2 texel, vec4 light) {
        if ((frameCounter & 1) == 0) {
            imageStore(abzaVL0, texel, light);
        } else {
            imageStore(abzaVL1, texel, light);
        }
    }

    void abzaVLStoreInfo(ivec2 texel, vec4 info) {
        if ((frameCounter & 1) == 0) {
            imageStore(abzaVLInfo0, texel, info);
        } else {
            imageStore(abzaVLInfo1, texel, info);
        }
    }
#endif

#endif
