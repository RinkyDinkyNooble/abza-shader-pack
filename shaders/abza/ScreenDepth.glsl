//
//  ABZA Shader: the depth on screen as Deferred0 keeps it in colortex6 for the passes up to Composite0, a float's bits: 0 to
//  1 with parallax, the hand's with 1 added, and the far terrain's (Voxy's) own depth below 0 where the chunk terrain drew
//  nothing. Its lowest bit marks the selection outline.
//

#ifndef ABZA_SCREEN_DEPTH_GLSL
#define ABZA_SCREEN_DEPTH_GLSL

// The hand's depth without its mark
float abzaUnmarkedDepth(uint kept) {
    float depth = uintBitsToFloat(kept);
    return depth - float(depth > 1.0);
}

float abzaScreenDepth(vec2 coord) {
    return abzaUnmarkedDepth(textureLod(colortex6, coord, 0.0).x);
}

#endif
