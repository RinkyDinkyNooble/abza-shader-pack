//
//  ABZA Shader: where a pixel's texel lies in the images of the kept reflections (abza/reflections/ReflectionAccumulation.glsl).
//  Their first two screens' widths take turns: even frames write the left one, odd frames the right. abzaRA is three screens
//  wide: the third holds this frame's rays as Composite0 traced them, for the pass that keeps them to read around a pixel
//

#ifndef ABZA_REFLECTION_PLACES_GLSL
#define ABZA_REFLECTION_PLACES_GLSL

// In this frame's half
ivec2 abzaRAWritten(ivec2 texel) {
    return texel + ivec2((frameCounter & 1) * int(screenSize.x), 0);
}

// In the previous frame's half
ivec2 abzaRARead(ivec2 texel) {
    return texel + ivec2((1 - (frameCounter & 1)) * int(screenSize.x), 0);
}

// This frame's rays, in abzaRA
ivec2 abzaRARays(ivec2 texel) {
    return texel + ivec2(2 * int(screenSize.x), 0);
}

#endif
