//
//  ABZA Shader: the rows of Shaders Companion's mirror info texture (the mod's API.md, mirror view protocol 3), one per
//  mirrored plane, for abza/reflections/Mirror.glsl and abza/reflections/MirrorLightPass.frag. Needs
//  ABZA_MIRROR_PROTOCOL (abza/reflections/Companion.glsl).
//

#ifndef ABZA_MIRROR_INFO_GLSL
#define ABZA_MIRROR_INFO_GLSL

// Bound by resource location in shaders.properties; without the mod Oculus binds Minecraft's missing texture
uniform sampler2D scMirrorInfo;

// One mirrored plane's view, a row of the info texture: the plane, the mirrored camera (the view's origin) relative
// to the camera, the view's matrix, its size in texels, its tile's corner in the textures, how far it has faded in
// since the mod started mirroring it, and its row (also its tile of colortex14)
struct AbzaMirrorPlane {
    vec4 plane;
    vec3 origin;
    mat4 toClip;
    vec2 size;
    vec2 tile;
    float fadeIn;
    #ifdef ABZA_FAR_TERRAIN
        float farRange;
    #endif
    int row;
};

// A row's header (texel 0: 4242, the protocol, the view's size in texels); false for an empty slot (or no mirror view
// this frame)
bool abzaMirrorRowHeader(int row, out vec4 header) {
    header = texelFetch(scMirrorInfo, ivec2(0, row), 0);
    return !(abs(header.x - 4242.0) > 0.5 || abs(header.y - float(ABZA_MIRROR_PROTOCOL)) > 0.5 || header.z < 1.0);
}

// A row's plane (texel 1)
vec4 abzaMirrorRowPlane(int row) {
    return texelFetch(scMirrorInfo, ivec2(1, row), 0);
}

// The rest of a row with a valid header: the origin, the matrix, the size, the far terrain's range in the view (texel 7
// w, 0 without far terrain), the fade-in and the tile
void abzaMirrorRowRest(int row, vec4 header, inout AbzaMirrorPlane mirror) {
    mirror.origin = texelFetch(scMirrorInfo, ivec2(2, row), 0).xyz;
    mirror.toClip = mat4(
        texelFetch(scMirrorInfo, ivec2(3, row), 0), texelFetch(scMirrorInfo, ivec2(4, row), 0),
        texelFetch(scMirrorInfo, ivec2(5, row), 0), texelFetch(scMirrorInfo, ivec2(6, row), 0)
    );
    mirror.size = header.zw;
    #ifdef ABZA_FAR_TERRAIN
        mirror.farRange = texelFetch(scMirrorInfo, ivec2(7, row), 0).w;
    #endif
    vec4 fadeAndTile = texelFetch(scMirrorInfo, ivec2(8, row), 0);
    mirror.fadeIn = clamp(fadeAndTile.x, 0.0, 1.0);
    mirror.tile = fadeAndTile.yz;
}

// A row's plane; false for an empty slot (or no mirror view this frame)
bool abzaMirrorPlaneOf(int row, out AbzaMirrorPlane mirror) {
    mirror.row = row;
    vec4 header;
    if (!abzaMirrorRowHeader(row, header)) {
        return false;
    }
    mirror.plane = abzaMirrorRowPlane(row);
    abzaMirrorRowRest(row, header, mirror);
    return true;
}

#endif
