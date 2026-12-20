#version 330 compatibility

#define ABZA_WORLD
#define ABZA_WORLD_INTERLOPER_ORBIT

#extension GL_ARB_shader_storage_buffer_object : enable
#extension GL_ARB_shading_language_420pack : enable
#extension GL_ARB_shading_language_packing : enable
#define ABZA_PLACE_WEATHER

#if MC_VERSION >= 11600 && MC_VERSION < 11700
    #define BEACON
#endif
#define END_PORTAL
#define USE_RAIN_PUDDLE

#include "/programs/gbuffers/Textured.frag"

/* RENDERTARGETS: 0,1,2,11 */
