//
//  ABZA Shader: the near field of Shaders Companion's fog data (the mod's API.md, "Fog", fog_near): for every block around
//  the camera its sky light, lamp light, outside air and, in a, whether it holds air at all. A filtered sample is divided by a,
//  so blocks without air don't count and nothing comes through a wall.
//

#ifndef ABZA_NEAR_AIR_GLSL
#define ABZA_NEAR_AIR_GLSL

#include "/abza/WorldPlace.glsl"

uniform sampler3D scFogNear;

// Its blocks across (the first value of abzaFogKeptInfo's w), 0 without it; set before the functions are used
float abzaNearWidth = 0.0;

// How far from the camera it reaches every way (blocks; 0 or less without it): 47 for a window 128 wide
float abzaNearReach() {
    return abzaWindowReach(abzaNearWidth);
}

// The texture coordinate of a point (relative to the camera) within its reach
vec3 abzaNearCoord(vec3 pos) {
    vec3 size = vec3(abzaNearWidth, 128.0, abzaNearWidth);
    return (vec3(cameraPositionInt & (ivec3(size) - 1)) + cameraPositionFract + pos) / size;
}

// Outside air at a texture coordinate, 0 to 1
float abzaNearOutside(vec3 coord) {
    vec4 field = textureLod(scFogNear, coord, 0.0);
    return field.a > 0.02 ? field.b / field.a : 0.0;
}

#endif
