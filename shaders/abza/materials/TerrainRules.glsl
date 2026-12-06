//
//  ABZA Shader: Terrain.frag's rules by a block's id (the material Terrain.vert gives it, its block.properties id), for
//  surfaces the gbuffers don't draw: Shaders Companion's far terrain (abza/far/FarMerge.glsl) and its cube and mirror
//  views (abza/reflections/ViewTexel.glsl). Also the face normal of the mod's data texels (cube_data, mirror_data,
//  far_data; the mod's API.md). Needs libs/Common.glsl.
//

#ifndef ABZA_TERRAIN_RULES_GLSL
#define ABZA_TERRAIN_RULES_GLSL

// A data texel's face normal from its red channel (octahedral, x in the high byte, y in the low), not normalised
vec3 abzaDataNormal(uint bits) {
    vec2 e = vec2(float(bits >> 8u), float(bits & 255u)) / 255.0 * 2.0 - 1.0;
    vec3 n = vec3(e, 1.0 - abs(e.x) - abs(e.y));
    if (n.z < 0.0) {
        n.xy = (1.0 - abs(n.yx)) * vec2(n.x >= 0.0 ? 1.0 : -1.0, n.y >= 0.0 ? 1.0 : -1.0);
    }
    return n;
}

// How much a block glows by its id's hard-coded emission (Terrain.frag's rules with HARDCODED_EMISSIVE), 0 without
float abzaHardcodedEmission(vec3 albedo, int material) {
    float emissive = 0.0;
    #ifdef HARDCODED_EMISSIVE
        int commonEmissive = max(0, material) & 0x7000;
        emissive = float(material == 8195);
        if (commonEmissive > 16384) {
            emissive = clamp(0.57 * length(albedo) + float(commonEmissive == 0x5000), 0.0, 1.0);
        }
        else if (material == 8198) {
            emissive = clamp(2.0 * albedo.r - 1.5 * albedo.g, 0.0, 1.0);
        }
        else if (material == 8200) {
            emissive = clamp(2.0 * albedo.b - 1.0 * albedo.r, 0.0, 1.0);
        }
        else if (material == 8197 || material == 8202) {
            emissive = clamp((0.8 * albedo.r - 1.2 * albedo.b) * dot(albedo, vec3(0.3333)), 0.0, 1.0);
        }
        else if (material == 8203) {
            emissive = float(pow2(albedo.r) > 0.3 * (pow2(albedo.b) + pow2(albedo.g)) + 0.3);
        }
        else if (material == 8204) {
            emissive = clamp(2.0 * albedo.b - 4.5 * albedo.r, 0.0, 1.0) + clamp(2.0 * albedo.r - 3.0 * albedo.b, 0.0, 1.0);
        }
        else if (material == 8205) {
            emissive = clamp(0.5 * albedo.b - 1.0 * albedo.r - 0.2, 0.0, 1.0);
        }
    #endif
    return emissive;
}

// Plants and leaves, which Deferred12 lights from the sky as if they faced up (MAT_GRASS)
bool abzaTerrainPlant(int material) {
    return (max(0, material) & 0x4800) == 0x4800 || material == 8198 || material == 8206 || material == 8207;
}

// Porosity as Terrain.frag sets it without a PBR pack: above 64.5 / 255 sunlight scatters through (plants, leaves)
float abzaTerrainPorosity(int material) {
    int commonPorosity = material == 8198 ? 0x4E00 : max(0, material) & 0x4E00;
    return commonPorosity > 16384 ? ((commonPorosity & 0x0800) != 0 ? 0.5 : 0.75) : 0.0;
}

#endif
