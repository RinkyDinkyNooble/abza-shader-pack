//
//  ABZA Shader: the texels of colortex6 and colortex7 that hold a number to keep in place of a depth, in the bottom row and the
//  top-right corner. Whatever reads either over the whole screen leaves them out.
//

#ifndef ABZA_KEPT_TEXELS_GLSL
#define ABZA_KEPT_TEXELS_GLSL

// Pairs of numbers, in the texel given and the one to its right.
// colortex6 from Deferred0 to the next frame's, beside the depths of abza/ScreenDepth.glsl and then Deferred11's: the turn of
// the held item, which follows the head's (radians around y and x), and its sway, how far it turned against the camera since
// the last frame
const ivec2 ABZA_KEPT_HAND_TURN = ivec2(0, 0);
const ivec2 ABZA_KEPT_HAND_SWAY = ivec2(2, 0);
const int ABZA_KEPT_HAND_TEXELS = 4;
// colortex6 from Composite6 to Composite7, beside the depths for depth of field: the sway
const ivec2 ABZA_KEPT_LENS_SWAY = ivec2(0, 0);
const int ABZA_KEPT_LENS_TEXELS = 2;
// colortex7's alpha, beside TAA's depths, and colortex6 from Composite9 to Composite10: the quick and the slow average of the
// metered brightness, and in the top-right corner (abzaKeptCorner) the depth in focus
const ivec2 ABZA_KEPT_QUICK_BRIGHTNESS = ivec2(0, 0);
const ivec2 ABZA_KEPT_SLOW_BRIGHTNESS = ivec2(1, 0);

ivec2 abzaKeptCorner() {
    return ivec2(screenSize - 0.5);
}

// Whether a texel is one of so many at the start of the bottom row
bool abzaKeptTexel(ivec2 texel, int count) {
    return texel.y < 1 && texel.x < count;
}

vec2 abzaKeptPair(ivec2 at) {
    return vec2(uintBitsToFloat(texelFetch(colortex6, at, 0).x), uintBitsToFloat(texelFetch(colortex6, at + ivec2(1, 0), 0).x));
}

#endif
