//
//  ABZA Shader: the half-resolution clouds (deferred13, abza/sky/HalfClouds.glsl) where a reflection reaches the sky in
//  a direction on screen (Composite0); colortex8 and colortex9 read as images
//

#ifndef ABZA_SCREEN_CLOUDS_GLSL
#define ABZA_SCREEN_CLOUDS_GLSL

// colortex8 and colortex9, their channels as abza/sky/HalfClouds.glsl writes them
layout(rgba16f) uniform readonly image2D colorimg8;
layout(rgba16f) uniform readonly image2D colorimg9;

// Bilinear over the computed half-resolution texels around halfPos: cloud light and cover. Returns their weight, 0 where
// none of the four is computed.
float abzaHalfResSample(vec2 halfPos, out vec4 clouds) {
    clouds = vec4(0.0);
    ivec2 corner = ivec2(floor(halfPos));
    vec2 blend = halfPos - vec2(corner);
    ivec2 lastTexel = ivec2(screenSize * 0.5) - 1;
    float totalWeight = 0.0;
    for (int i = 0; i < 4; i++) {
        ivec2 offset = ivec2(i & 1, i >> 1);
        ivec2 texel = clamp(corner + offset, ivec2(0), lastTexel);
        float weight = abzaCornerWeight(blend, offset) * fract(imageLoad(colorimg9, texel).a) * 2.0;
        clouds += imageLoad(colorimg8, texel) * weight;
        totalWeight += weight;
    }
    if (totalWeight < 1e-3) {
        return 0.0;
    }
    clouds /= totalWeight;
    return totalWeight;
}

// The half-resolution clouds the camera sees in worldDir, and the share they answer: 0 where that direction is off screen
// or not computed, 1 from a tenth of the screen inside its edges on
float abzaScreenClouds(vec3 worldDir, out vec4 clouds) {
    clouds = vec4(0.0);
    vec3 viewDir = mat3(gbufferModelView) * worldDir;
    if (viewDir.z > -1e-3) {
        return 0.0;
    }
    vec2 projPos = viewToProjectionPos(viewDir).xy;
    #ifdef TAA
        projPos += taaOffset;
    #endif
    vec2 coord = projPos * 0.5 + 0.5;
    vec2 inside = 0.5 - abs(coord - 0.5);
    if (min(inside.x, inside.y) <= 0.0) {
        return 0.0;
    }
    return smoothstep(0.0, 0.1, min(inside.x, inside.y)) * smoothstep(0.0, 0.5, abzaHalfResSample(coord * screenSize * 0.5 - 0.5, clouds));
}

#endif
