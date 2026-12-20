#version 430 compatibility

#define ABZA_WORLD
#define ABZA_WORLD_INTERLOPER_ORBIT

#extension GL_ARB_shader_storage_buffer_object : enable
#extension GL_ARB_shading_language_420pack : enable

#define SHADOW_AND_SKY

#include "/abza/reflections/ReflectionHistoryPass.comp"
