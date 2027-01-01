//
//  ABZA Shader: how the pack tells that a texture is Shaders Companion's and laid out as it expects: the number its info starts
//  with, and the protocol, the number of its layout (the mod's API.md). Without the mod Oculus binds Minecraft's missing
//  texture, which has neither. tools/check.py compares these numbers with the mod's source.
//

#ifndef ABZA_COMPANION_LINK_GLSL
#define ABZA_COMPANION_LINK_GLSL

// The cube, the mirror views, the far terrain, the lattice, the fluid table, the rain cover
#define ABZA_SC_MAGIC 4242
#define ABZA_SC_CUBE_PROTOCOL 2
#define ABZA_SC_MIRROR_PROTOCOL 3
#define ABZA_SC_FAR_PROTOCOL 1
#define ABZA_SC_LATTICE_PROTOCOL 1
#define ABZA_SC_FLUIDS_PROTOCOL 1
#define ABZA_SC_RAIN_COVER_PROTOCOL 1
// Within the lattice's info: the openness field, the detail, the blocks' colours
#define ABZA_SC_FIELD_MAGIC 4243
#define ABZA_SC_FIELD_PROTOCOL 1
#define ABZA_SC_DETAIL_MAGIC 4244
#define ABZA_SC_DETAIL_PROTOCOL 1
#define ABZA_SC_COLOURS_MAGIC 4245
#define ABZA_SC_COLOURS_PROTOCOL 1
#define ABZA_SC_CLOUDS_MAGIC 4245
#define ABZA_SC_CLOUDS_PROTOCOL 1
#define ABZA_SC_FOG_MAGIC 4246
#define ABZA_SC_FOG_PROTOCOL 3
#define ABZA_SC_HEAT_MAGIC 4247
#define ABZA_SC_HEAT_PROTOCOL 1
#define ABZA_SC_LAMPS_MAGIC 4248
#define ABZA_SC_LAMPS_PROTOCOL 1
// The material table's bytes
#define ABZA_SC_MATERIALS_MAGIC 42
#define ABZA_SC_MATERIALS_PROTOCOL 1

// Whether an info texture's first two values are these
bool abzaLinked(vec2 head, int magic, int protocol) {
    return head == vec2(magic, protocol);
}

bool abzaLinked(ivec2 head, int magic, int protocol) {
    return head == ivec2(magic, protocol);
}

#endif
