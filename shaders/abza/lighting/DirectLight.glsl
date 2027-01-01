//
//  ABZA Shader: the direct light on an opaque surface, on screen (Deferred11) and in the mirror views (deferred14): the
//  sun's or the moon's, or the End flash's. Needs libs/Shadow.glsl, abza/lighting/Sheen.glsl and Deferred11's shadow filter
//

#include "/abza/lighting/RockShadow.glsl"

struct AbzaLitSurface {
    AbzaMaterial material;
    // Linear
    vec3 albedo;
    float porosity;
    float skyLevel;
    float materialID;
    // Relative to the camera, and its geometry normal
    vec3 worldPos;
    vec3 worldGeoNormal;
    // Blocks from the eye
    float eyeDistance;
    // From the eye to the surface, and the surface's normal, both in the space of the light's direction
    vec3 viewDir;
    vec3 normal;
};

// lightDir: the light's direction, in the surface's space. visibility: the share of it left by shadows found elsewhere
// (Deferred11's on screen). underClouds: whether the clouds shade the surface. soft: the soft shadow filter (with PCSS) in
// place of a single sample. noise: 0 to 1
vec3 abzaDirectLight(AbzaLitSurface surface, vec3 lightDir, float visibility, bool underClouds, bool soft, vec2 noise) {
    #ifdef ABZA_SHADOWS
        float weather = abzaWeatherAt(surface.worldPos);
        #ifdef END_FLASH
            vec3 light = endFlashIntensity * vec3(0.5, 0.2, 0.8) * abzaSunlight(weather);
        #else
            vec3 light = sunColor * abzaSunlight(weather);
        #endif
        light *= visibility;
        #if defined SHADOW_AND_SKY && defined CLOUD_SHADOW
            if (underClouds) {
                light *= cloudShadow(surface.worldPos, shadowDirection);
            }
        #endif

        AbzaMaterial material = surface.material;
        float NdotL = clamp(dot(surface.normal, lightDir), 0.0, 1.0);
        float NdotV = clamp(dot(-surface.viewDir, surface.normal), 0.0, 1.0);
        vec3 diffuse = surface.albedo * abzaDiffuseWeight(material, NdotV);
        vec3 specular = abzaSunHighlight(material, surface.viewDir, lightDir, surface.normal, NdotL, NdotV) +
            abzaSunSheen(surface.viewDir, lightDir, surface.normal, NdotL, NdotV, material.smoothness, material.metalness, surface.materialID);
        vec3 subsurfaceScattering = float(surface.porosity > 64.5 / 255.0) * light * diffuse;
        light *= diffuse + specular;

        #ifdef FIX_HELD_SHADOW
            bool held = surface.materialID == MAT_HAND;
        #else
            const bool held = false;
        #endif
        vec3 lightBefore = light;
        vec3 subsurfaceBefore = subsurfaceScattering;
        #ifdef PCSS
            if (soft) {
                percentageCloserSoftShadow(
                    surface.worldPos, surface.worldGeoNormal, NdotL, surface.eyeDistance, material.smoothness, surface.porosity, surface.skyLevel, weather, held, noise,
                    light, subsurfaceScattering
                );
            }
            else
        #endif
        {
            singleSampleShadow(surface.worldPos, surface.worldGeoNormal, NdotL, material.smoothness, surface.porosity, surface.skyLevel, weather, held, light, subsurfaceScattering);
        }
        #ifdef ABZA_FAR_TERRAIN
            abzaFarShadow(
                surface.worldPos, surface.worldGeoNormal, NdotL, material.smoothness, surface.porosity, surface.skyLevel, weather, noise.y,
                lightBefore, subsurfaceBefore, light, subsurfaceScattering
            );
        #endif
        #ifdef ABZA_ROCK_SHADOW
            if (any(greaterThan(light + subsurfaceScattering, vec3(0.0)))) {
                float throughRock = abzaRockShadow(surface.worldPos + surface.worldGeoNormal * 0.05, surface.skyLevel);
                light *= throughRock;
                subsurfaceScattering *= throughRock;
            }
        #endif
        return light + subsurfaceScattering * abzaPlantGlow(surface.viewDir, lightDir);
    #else
        return vec3(0.0);
    #endif
}
