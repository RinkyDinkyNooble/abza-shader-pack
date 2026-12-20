//
//  ABZA Shader: where opaque blocks too rough to mirror anything take their reflections from
//

#ifndef ABZA_ROUGH_SOURCE_GLSL
#define ABZA_ROUGH_SOURCE_GLSL

// 0 the light around them, without rays (abzaSoftLight); else a ray each, as smoother blocks
#define ROUGH_REFLECTION_SOURCE 1 // [0 1]

// Smoothness up to which a block counts as rough
#define ABZA_ROUGH_SMOOTHNESS 0.65

#endif
