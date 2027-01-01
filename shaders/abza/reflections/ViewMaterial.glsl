//
//  ABZA Shader: surfaces with a material class (abza/materials/MaterialClass.glsl) found off screen, in Shaders Companion's cube
//  and mirror views and its lattice, lit with the screen's own material model (abza/lighting/Material.glsl, Sheen.glsl)
//  and the reflection Composite0 would trace for them. Off screen there is no second bounce, so that reflection is what
//  Composite0 takes where its rays find nothing (the sky under open sky, the indoor fill under cover), and the ground for
//  rays that point down. Without a class the same functions light a rough surface (F0 0.04, no reflection).
//

#ifndef ABZA_VIEW_MATERIAL_GLSL
#define ABZA_VIEW_MATERIAL_GLSL
    #include "/abza/materials/MaterialClass.glsl"
    #include "/abza/lighting/Sheen.glsl"
    #include "/abza/reflections/Reflections.glsl"

    // Albedo taken for the ground a classed surface reflects when its reflection points down (no colours are known
    // there; the lattice's hits take the same)
    #define ABZA_VIEW_GROUND_ALBEDO 0.3

    // The material of class materialClass on a surface of this albedo (linear); false, and a rough surface, for class 0 or
    // without the mod's table. The mirror class counts as 0: off screen nothing tells a block's mirror from its frame
    bool abzaViewMaterial(int materialClass, vec3 albedo, out AbzaMaterial material) {
        vec3 values;
        bool classed = abzaMaterialValues(materialClass == ABZA_CLASS_MIRROR ? 0 : materialClass, values);
        material = abzaMaterial(values.r, values.g, albedo);
        return classed;
    }

    // The light on the ground under a surface: its ambient light facing up and the sun by the surface's own sky light
    vec3 abzaViewGroundLight(float blockLevel, float skyLevel, vec3 worldPos, vec3 nightLight) {
        vec3 light = abzaAmbientLight(blockLevel, skyLevel, worldPos, vec3(0.0, 1.0, 0.0), false, nightLight) * ABZA_ROUGH_AMBIENT;
        #if defined SHADOW_AND_SKY && ABZA_DIRECT_LIGHT == 1
            light += sunColor * abzaSunlight(abzaWeatherAt(worldPos)) * clamp(shadowDirection.y, 0.0, 1.0) * skyLevel * skyLevel * abzaSurfaceCloudShadow(worldPos);
        #endif
        return light;
    }

    // What a ray in a direction reaches from a place with this light, without tracing it: the sky (times the sky light,
    // with the indoor fill for the rest, as Composite0 does where its rays find nothing) or, pointing down, the ground
    // (abzaViewGroundLight)
    vec3 abzaViewSurroundings(vec3 worldDir, vec3 worldPos, float blockLevel, float skyLevel, vec3 nightLight) {
        // Open sky: the sky's colour straight up, for every reflected direction
        vec3 light = skyColorUp;
        #ifdef LIGHT_LEAKING_FIX
            light = light * skyLevel + abzaIndoorFill(blockLevel, worldPos) * (1.0 - skyLevel);
        #endif
        float ground = 1.0 - smoothstep(-0.2, 0.05, worldDir.y);
        if (ground > 0.0) {
            light = mix(light, abzaViewGroundLight(blockLevel, skyLevel, worldPos, nightLight) * ABZA_VIEW_GROUND_ALBEDO, ground);
        }
        return light;
    }

    // The reflection Composite0 would add for this surface (worldPos relative to the camera, seen along rayDir): its
    // traced share of the surface, by the Fresnel weight, of its surroundings (abzaViewSurroundings). None on a surface
    // Sundial doesn't trace reflections for.
    vec3 abzaViewReflection(AbzaMaterial material, vec3 rayDir, vec3 normal, vec3 worldPos, float blockLevel, float skyLevel, vec3 nightLight) {
        float strength = 1.0 - abzaRoughShare(material);
        if (strength < 1e-5) {
            return vec3(0.0);
        }
        float NdotV = clamp(dot(-rayDir, normal), 0.0, 1.0);
        vec3 light = abzaViewSurroundings(reflect(rayDir, normal), worldPos, blockLevel, skyLevel, nightLight);
        return light * F_AdobeF82(material.f0, material.f82, NdotV) * strength;
    }

    // A classed surface found off screen, with the simple lighting of the cube's reflections (abzaSurfaceLight: one
    // shadow sample, no occlusion): albedo linear, normal facing the viewer, rayDir from the viewer to worldPos
    // groundPlant, ambientShade and directShade as abzaSurfaceLight takes them (steady ambient occlusion)
    vec3 abzaViewClassedLight(
        AbzaMaterial material, vec3 albedo, vec3 normal, vec3 rayDir, vec3 worldPos, float blockLevel, float skyLevel, bool groundPlant, float ambientShade, float directShade
    ) {
        float NdotV = clamp(dot(-rayDir, normal), 0.0, 1.0);
        vec3 nightLight = abzaNightLight();
        vec3 color = albedo * abzaAmbientLight(blockLevel, skyLevel, worldPos, normal, false, nightLight) * abzaAmbientWeight(material, NdotV) * ambientShade;
        #if defined SHADOW_AND_SKY && ABZA_DIRECT_LIGHT == 1
            float NdotL = dot(normal, shadowDirection);
            if (NdotL > 0.0) {
                color += abzaSurfaceSunlight(skyLevel, worldPos, normal, NdotL) * NdotL * directShade *
                    (albedo * abzaDiffuseWeight(material, NdotV) + abzaSunHighlight(material, rayDir, shadowDirection, normal, NdotL, NdotV));
            }
        #endif
        #ifdef ABZA_LAMPS
            vec3 lamps = abzaLampLight(material, albedo, worldPos, worldPos, normal, normal, rayDir, float(MAT_DEFAULT), 0.0, groundPlant, false, vec2(0.0)) * directShade;
            color += lamps;
            #ifdef ABZA_LAMP_SHARE
                abzaLampsHere = lamps;
            #endif
        #endif
        return color + abzaViewReflection(material, rayDir, normal, worldPos, blockLevel, skyLevel, nightLight);
    }

    // The class of a texel of the mod's views by its id field (cube_data.b): a block's from its id, none for entities
    int abzaViewTexelClass(uint id) {
        return id < 0x8000u ? abzaMaterialClassOf(int(id) - 1) : 0;
    }
#endif
