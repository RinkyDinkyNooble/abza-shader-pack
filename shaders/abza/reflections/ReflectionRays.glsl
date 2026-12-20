//
//  ABZA Shader: the directions of the rays the hand's reflections take within a surface's lobe (Composite0)
//

#ifndef ABZA_REFLECTION_RAYS_GLSL
#define ABZA_REFLECTION_RAYS_GLSL

// The pair (0 to 1) that picks a pixel's ray within the surface's lobe: the points of Sobol's first two dimensions, numbered
// first over a tile's 8 x 8 pixels, then over the tiles of 64 x 64 pixels, then over the rest, so that every square of 16 x 16 and
// of 64 x 64 pixels, wherever it lies, holds an even spread of directions in each frame (abza/reflections/HandReflections.glsl
// averages such squares). All of them move on by a step of the R2 sequence each frame.
vec2 abzaReflectionNoise(ivec2 texel) {
    uint index = interleave_32bit(uvec2(texel & 7)) | (interleave_32bit(uvec2(texel >> 3) & 7u) << 6) | (interleave_32bit(uvec2(texel >> 6) & 3u) << 12);
    // The second dimension's digits: digit i is the parity of the index's digits j with C(j, i) odd
    uint second = index;
    second ^= (second >> 1) & 0x55555555u;
    second ^= (second >> 2) & 0x33333333u;
    second ^= (second >> 4) & 0x0F0F0F0Fu;
    second ^= (second >> 8) & 0x00FF00FFu;
    vec2 point = vec2(bitfieldReverse(uvec2(index, second)) >> 16u) / 65536.0;
    return fract(point + vec2(0.7548776662, 0.5698402910) * float(frameCounter & 255));
}

#endif
