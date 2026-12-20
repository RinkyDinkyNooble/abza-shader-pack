//
//  ABZA Shader: where the water the camera is in ends on a pixel's ray before the surface the pixel shows: at the clear glass
//  of a dry room (deferred98_a writes it to colortex15, below 0: abzaEyeWaterEnd in abza/liquids/WaterBehind.glsl)
//

#ifndef ABZA_EYE_WATER_GLSL
#define ABZA_EYE_WATER_GLSL

uniform sampler2D colortex15;

// How many blocks that water reaches; past every surface where it doesn't end before the pixel's
float abzaEyeWaterReach(ivec2 texel) {
    float data = texelFetch(colortex15, texel, 0).r;
    return data < 0.0 ? -data : 1e6;
}

#endif
