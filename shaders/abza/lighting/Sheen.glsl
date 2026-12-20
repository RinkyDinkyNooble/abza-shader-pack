//
//  ABZA Shader: what the sun does on an opaque surface besides its diffuse light: the highlight, the sunshine sheen (a
//  highlight on rough blocks) and the light through plants toward it
//

#ifndef ABZA_SHEEN_GLSL
#define ABZA_SHEEN_GLSL

#include "/abza/lighting/Material.glsl"

// The sun's highlight. viewDir (from the eye to the surface), lightDir and normal in one space
vec3 abzaSunHighlight(AbzaMaterial material, vec3 viewDir, vec3 lightDir, vec3 normal, float NdotL, float NdotV) {
    return sunlightSpecular(viewDir, lightDir, normal, material.smoothness * 0.995, NdotL, NdotV, material.f0, material.f82) *
        airAbsorption(11.4 * material.smoothness) * clamp(19.0 - material.smoothness * 20.0, 0.0, 1.0);
}

// Direct-light highlight on surfaces without their own smoothness, as if they had smoothness SUN_SHEEN_FOCUS.
// Smooth, wet and metal surfaces keep Sundial's specular; plants, held items and lines (block outline) get none.
vec3 abzaSunSheen(vec3 viewDir, vec3 lightDir, vec3 normal, float NdotL, float NdotV, float smoothness, float metalness, float materialID) {
    if (smoothness > 1e-3 || metalness > 1e-3 || materialID == float(MAT_GRASS) || materialID == float(MAT_HAND) || materialID == float(MAT_LINE)) {
        return vec3(0.0);
    }
    return sunlightSpecular(viewDir, lightDir, normal, SUN_SHEEN_FOCUS, NdotL, NdotV, vec3(0.04), vec3(1.0)) * SUN_SHEEN;
}

// Multiplier for light through plants and leaves (Sundial's subsurface scattering): 1 looking away from the sun, 1 + PLANT_GLOW looking straight at it
float abzaPlantGlow(vec3 viewDir, vec3 lightDir) {
    float towardSun = clamp(dot(viewDir, lightDir), 0.0, 1.0);
    return 1.0 + PLANT_GLOW * pow2(pow2(towardSun));
}

#endif
