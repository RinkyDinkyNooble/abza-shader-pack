//
//  What abza/lighting/SoftShadow.glsl and SingleShadow.glsl look up, in the sun's shadow map. Include it right before them.
//  coord: a place in the shadow map (distortShadowCoord); in ABZA_SHADOW_MAGNIFIED one before the distortion
//

#undef ABZA_SHADOW_OPEN
#undef ABZA_SHADOW_DEPTH
#undef ABZA_SHADOW_GLASS
#undef ABZA_SHADOW_GLASS_COLOR
#undef ABZA_SHADOW_MAGNIFIED
#undef ABZA_SHADOW_LEAST_BLUR
#undef ABZA_SHADOW_FADE
// The share of light that what is solid lets through, the depth of the first thing there, the share that no glass colours
// (coord in the glass' quarter), and the root of the glass' colour
#define ABZA_SHADOW_OPEN(coord) textureLod(shadowtex0, coord, 0.0)
#define ABZA_SHADOW_DEPTH(coord) textureLod(shadowtex1, coord, 0.0).r
#define ABZA_SHADOW_GLASS(coord) textureLod(shadowtex0, coord, 0.0)
#define ABZA_SHADOW_GLASS_COLOR(coord) textureLod(shadowcolor0, coord, 0.0).rgb
// How much larger the shadow map shows this place than the one before the distortion, and the least width of a soft edge
#define ABZA_SHADOW_MAGNIFIED(clipLengthInv, coord) (clipLengthInv * log2(distortionStrength / clipLengthInv + 1.0) / log2(distortionStrength + 1.0))
#define ABZA_SHADOW_LEAST_BLUR(magnified) (0.02 * SHADOW_EDGE_SOFTNESS * shadowDistance / magnified)
// The light through plants gives way to the sky light's at the end of the shadow distance
#ifdef SUBSURFACE_SCATTERING_FADE
    #define ABZA_SHADOW_FADE
#endif
