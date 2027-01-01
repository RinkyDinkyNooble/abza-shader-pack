//
//  ABZA Shader: reflections on far surfaces. A lamp far from what mirrors it fills a thousandth of the reflection's lobe or less,
//  so few rays meet it, and a far block covers few pixels the filter (Composite1 to 3) could average. One or two lucky rays then
//  light its whole face and fade as they leave the average: the reflection swells and fades with the camera still. So from
//  ABZA_FAR_REFLECTIONS blocks on every pixel traces each frame, whatever the rate (abza/reflections/ReflectionRate.glsl), and
//  more of its rays are kept while it rests on screen, at their own place (abza/reflections/ReflectionAccumulation.glsl).
//

#ifndef ABZA_FAR_REFLECTIONS_GLSL
#define ABZA_FAR_REFLECTIONS_GLSL

#include "/abza/reflections/ReflectionRate.glsl"

// Blocks from the camera from which a surface counts as far, and from which it does in full
#define ABZA_FAR_REFLECTIONS 12.0
#define ABZA_FAR_REFLECTIONS_FULL 24.0
// How many times the rays of a near surface one keeps that is far in full, at rest
#define ABZA_FAR_KEPT 8.0

// How far a surface at this distance counts as a far one, 0 to 1
float abzaFarShare(float surfaceDistance) {
    return smoothstep(ABZA_FAR_REFLECTIONS, ABZA_FAR_REFLECTIONS_FULL, surfaceDistance);
}

// How many times the rays of a near surface a far one keeps. farShare: abzaFarShare; moved: how many pixels it moved on screen since
// the last frame. From a pixel a frame on no more frames than where tiles take turns to trace, as what is kept is blurred a little
// by each move
float abzaFarKept(float farShare, float smoothness, float moved) {
    float moving = smoothness <= ABZA_SHARED_SMOOTHNESS ? float(ROUGH_REFLECTION_RATE) : 1.0;
    return mix(moving, max(ABZA_FAR_KEPT, moving), farShare * (1.0 - smoothstep(0.1, 1.0, moved)));
}

// A value above 0 as half floats hold it, rounded up as often as it lies near the next one. The card cuts off what they can't
// hold: over a hundred kept frames that loses a few percent of the light
vec4 abzaRoundedHalf(vec4 value, ivec2 texel) {
    NoiseGenerator noiseGenerator = initNoiseGenerator(uvec2(texel), uint(frameCounter));
    // (the value's exponent alone: the power of two at or under it)
    vec4 steps = uintBitsToFloat(floatBitsToUint(max(value, vec4(6.2e-5))) & 0x7F800000u) / 1024.0;
    return floor(value / steps + vec4(nextVec2(noiseGenerator), nextVec2(noiseGenerator))) * steps;
}

#endif
