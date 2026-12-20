//
//  ABZA Shader: the sky's light from above (skyColorUp) for the reflections' rays (Composite0), worked out once a frame, the frame
//  before (ReflectionHistoryPass.comp)
//

#ifndef ABZA_REFLECTED_SKY_LIGHT_GLSL
#define ABZA_REFLECTED_SKY_LIGHT_GLSL

// (shaders.properties)
layout(std430, binding = 2) buffer abzaReflectedSkyBuffer {
    vec4 abzaReflectedSkyLight;
};

#endif
