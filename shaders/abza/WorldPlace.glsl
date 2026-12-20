//
//  ABZA Shader: places in the world. The x and z of cameraPosition aren't the world's far from its centre: past 30,000 blocks
//  Iris moves them by whole 30,000s, and moves them back only where the camera crosses a border the other way. What has its own
//  place in the world (the mod's maps, clouds every player sees alike) takes x and z from here; y is always the world's.
//

#ifndef ABZA_WORLD_PLACE_GLSL
#define ABZA_WORLD_PLACE_GLSL

uniform vec3 cameraPositionFract;
uniform ivec3 cameraPositionInt;

// World x and z of a point relative to the camera
vec2 abzaWorldXZ(vec2 pos) {
    return vec2(cameraPositionInt.xz) + (cameraPositionFract.xz + pos);
}

// The camera's world x and z within something that repeats every period blocks: small numbers however far out the camera is,
// for shapes finer than a float's steps there (1/16 of a block a million blocks out)
vec2 abzaCameraWithin(float period) {
    return mod(vec2(cameraPositionInt.xz), period) + cameraPositionFract.xz;
}

// How far from the camera one of the mod's windows reaches every way, around the camera's 16-block section, so many blocks
// across and 128 high (blocks; 0 or less: there is none)
float abzaWindowReach(float width) {
    return min(47.0, 0.5 * width - 17.0);
}

#endif
