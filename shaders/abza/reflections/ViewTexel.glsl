//
//  ABZA Shader: a texel of Shaders Companion's cube and mirror views (the mod's API.md, cube_data) decoded for every
//  reader: its surface's normal, light and id, and how much it glows by the rules the screen gives the same surface
//  (Terrain.frag's for blocks, abza/far/FarMerge.glsl's light level for the far terrain, the light level for modded
//  liquids, the glowing layers of entities). Included by abza/reflections/Companion.glsl, after
//  abza/reflections/SurfaceLight.glsl.
//

#ifndef ABZA_VIEW_TEXEL_GLSL
#define ABZA_VIEW_TEXEL_GLSL

#include "/abza/liquids/RainCover.glsl"
#include "/abza/liquids/Fluids.glsl"
#include "/abza/materials/TerrainRules.glsl"
#include "/abza/materials/BlockIds.glsl"

// Whether a texel's id field is water: a water block (the mod's far water too) or a water cauldron's water
bool abzaCompanionIsWater(uint id) {
    return id == 8193u || id == 8195u;
}

// The share of the light behind it that glass of this colour (linear) and alpha lets through, as Composite5 stains what is seen
// through a pane
vec3 abzaGlassStain(vec3 albedo, float alpha) {
    return exp2(sqrt(alpha * 1.5) * log2(clamp(albedo * (1.0 - 0.5 * alpha * alpha), 1e-5, 1.0)));
}

// How much a block glows, by the same rules Terrain.frag uses for terrain on screen: the block id's hard-coded
// emission, glowing ores, and full block light on blocks block.properties doesn't list (modded light sources)
float abzaCompanionEmission(vec3 albedo, int material, float blockLevel) {
    float emissive = abzaHardcodedEmission(albedo, material);
    #ifdef GLOWING_ORES
        if (material >= ABZA_ORE_FIRST && material <= ABZA_ORE_LAST) {
            emissive = max(emissive, abzaOreMask(albedo, material) * GLOWING_ORE_STRENGTH);
        }
    #endif
    #ifdef MOD_LIGHT_DETECTION
        if (blockLevel > 0.999 && material < 0) {
            emissive += float(emissive < 1e-3);
        }
    #endif
    return emissive;
}

// The material Terrain.vert gives a block (its block.properties id, -1 when not listed) on a face with this normal:
// the plant bits it sets by the face's shape (crossed plant quads have diagonal normals)
int abzaCompanionMaterial(int id, vec3 normal) {
    bool crossed = abs(max(abs(normal.x), abs(normal.z)) - 0.5) < 0.4;
    if (id < 0) {
        #ifdef MOD_PLANT_DETECTION
            return crossed ? 19968 : id;
        #else
            return id;
        #endif
    }
    if (id == 8206 || id == 8207) {
        return crossed ? 18432 + (id - 8206) * 1024 : 0;
    }
    if (id == 8209) {
        return crossed ? 18944 : 16896;
    }
    if (id == 8210) {
        return 18944;
    }
    return id;
}

// A view texel's data: its surface's world-space normal, turned to face the ray as Terrain.frag turns surfaces drawn on
// both sides (plants, panes) to the camera; its block light and sky light (0 to 1; the sky light raised to full where
// the rain cover finds the column open, abzaOpenSkyLight); its id field (0 a block block.properties doesn't list, 1 to
// 32767 a block's block.properties id + 1, the mod's far terrain included, from 0x8000 an entity); its own light (cube_data's a:
// a block's light level / 15, 1 on an entity's glowing layers); and whether it is a plant for the lamps' shadows (abzaGroundPlant)
struct AbzaViewTexel {
    vec3 normal;
    float blockLevel;
    float skyLevel;
    uint id;
    float ownLight;
    bool groundPlant;
};

// A view texel from its data texel; surfacePos is its surface point relative to the camera, rayDir the direction the
// view's ray reached it in
AbzaViewTexel abzaViewTexel(vec4 rawData, vec3 surfacePos, vec3 rayDir) {
    AbzaViewTexel texel;
    uvec3 data = uvec3(round(rawData.rgb * 65535.0));
    vec3 normal = normalize(abzaDataNormal(data.r));
    texel.normal = dot(normal, rayDir) > 0.0 ? -normal : normal;
    texel.blockLevel = float(data.g >> 8u) / 255.0;
    texel.skyLevel = abzaOpenSkyLight(float(data.g & 255u) / 255.0, surfacePos, texel.normal);
    texel.id = data.b;
    texel.ownLight = rawData.a;
    texel.groundPlant = false;
    #ifdef ABZA_LAMPS_GROUND
        if (data.b < 0x8000u) {
            texel.groundPlant = abzaGroundPlant(int(data.b) - 1, normal);
            texel.id = uint(abzaListedId(int(data.b) - 1) + 1);
        }
    #endif
    return texel;
}

// The material Terrain.vert gives a block texel's block (abzaCompanionMaterial); 0 for an entity
int abzaViewTexelMaterial(AbzaViewTexel texel) {
    return texel.id >= 0x8000u ? 0 : abzaCompanionMaterial(int(texel.id) - 1, texel.normal);
}

// Whether a surface point of a view (relative to the camera) lies in the mod's far terrain: past the chunk terrain, where
// the views hold far terrain only
bool abzaViewFar(vec3 surfacePos) {
    #ifdef ABZA_FAR_TERRAIN
        return abzaPastChunks(surfacePos) >= 1.0;
    #else
        return false;
    #endif
}

// How much a view texel glows, from its colour as the mod wrote it (encoded) and its surface point relative to the
// camera: an entity's glowing layers; a block's emission by Terrain.frag's rules (abzaCompanionEmission), on the far
// terrain otherwise by its light level as abza/far/FarMerge.glsl gives it (none up to level 8, full from 14); and a
// modded liquid (an id in the fluid table's range) at least its light level, which is the fluid table's glow unless
// the mod's fluid config sets another
float abzaViewTexelEmission(AbzaViewTexel texel, vec3 albedo, vec3 surfacePos) {
    if (texel.id >= 0x8000u) {
        return texel.ownLight;
    }
    int id = int(texel.id) - 1;
    float emissive = abzaCompanionEmission(albedo, id, texel.blockLevel);
    if (emissive < 1e-3 && abzaViewFar(surfacePos)) {
        emissive = smoothstep(8.0 / 15.0, 14.0 / 15.0, texel.ownLight);
    }
    if (abzaLiquidSlotOf(id) > 0) {
        emissive = max(emissive, texel.ownLight);
    }
    return emissive;
}

#endif
