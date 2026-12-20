//
//  ABZA Shader: Sundial's material model for opaque surfaces: what a surface's smoothness, metalness and colour make of
//  the light on it. For Deferred11 and Deferred12 on screen, the mirror views' lighting and what reflections find
//

#ifndef ABZA_MATERIAL_GLSL
#define ABZA_MATERIAL_GLSL

struct AbzaMaterial {
    float smoothness;
    // 0 or 1 (Sundial's named metals and metal by albedo are 1)
    float metalness;
    vec3 f0;
    vec3 f82;
};

// A material from the smoothness and metalness a specular map gives, on a surface of this albedo (linear)
AbzaMaterial abzaMaterial(float smoothness, float metalness, vec3 albedo) {
    AbzaMaterial material = AbzaMaterial(smoothness, metalness, vec3(0.04), vec3(1.0));
    #ifdef LABPBR_F0
        material.f0 = mix(material.f0, vec3(metalness), step(0.001, metalness));
        material.f82 = hardcodedMetal(metalness);
        material.metalness = step(229.5 / 255.0, metalness);
    #endif
    material.f0 = mix(material.f0, albedo, material.metalness);
    return material;
}

// The share of a surface's reflection left to its ambient light instead of being traced (Composite0 traces the rest): 1 on
// a rough surface
float abzaRoughShare(AbzaMaterial material) {
    float roughShare = pow(1.0 - material.smoothness, 5.0);
    #ifndef FULL_REFLECTION
        roughShare = 1.0 - (1.0 - roughShare) * sqrt(clamp(material.smoothness - (1.0 - material.smoothness) * (1.0 - 0.6666 * material.metalness), 0.0, 1.0));
    #endif
    return roughShare;
}

// Weight of diffuse direct light (1 on a rough surface, 0 on metal)
vec3 abzaDiffuseWeight(AbzaMaterial material, float NdotV) {
    return (1.0 - material.metalness) * diffuseAbsorptionWeight(NdotV, material.smoothness, material.f0, material.f82);
}

// Weight of ambient light (ABZA_ROUGH_AMBIENT on a rough surface)
vec3 abzaAmbientWeight(AbzaMaterial material, float NdotV) {
    return abzaDiffuseWeight(material, NdotV) + abzaRoughShare(material) / PI;
}

#endif
