//
//  ABZA Shader: the light of a reflection that meets nothing indoors, and the far surfaces fog leaves no reflection on
//

#ifndef ABZA_REFLECTIONS_GLSL
#define ABZA_REFLECTIONS_GLSL

// Light on the surfaces around a reflecting point that the reflection can't see: the block light and the minimum light
// at that point (as Composite5 lights translucent surfaces) on surfaces of albedo INDOOR_REFLECTION. worldPos is the
// point relative to the camera.
vec3 abzaIndoorFill(float blockLevel, vec3 worldPos) {
    return (abzaBlockLight(blockLevel, worldPos) + 3e-4) * INDOOR_REFLECTION;
}

#ifdef ABZA_FAR_TERRAIN
    // Whether the fog hides a far surface (view position viewPos) so fully in this weather that its reflection can't
    // show: the air and rain fog of Composite5 (solidAtmosphereScattering seen from the eye) lets through under 2% of its
    // light, and that together with Composite14's rain bloom fog under 0.1%. Never outside the overworld's fog.
    bool abzaFarFogHides(vec3 viewPos) {
        #ifdef ABZA_WORLD_AIR
            // The world's fog of rain, by the places the view ray passes
            if (abzaFogKeptOn()) {
                return abzaRainHides(mat3(gbufferModelViewInverse) * viewPos);
            }
        #endif
        #if defined ATMOSPHERE_SCATTERING_FOG && defined SHADOW_AND_SKY && !defined NETHER && !defined THE_END
            if (weatherStrength < 0.05 || isEyeInWater != 0) {
                return false;
            }
            float viewDistance = length(viewPos);
            vec2 originDensity = exp2(earthScaledHeight - abzaCameraRadius() / scaledHeight * 1.44269502);
            float eyeSkyLight = clamp(eyeBrightnessSmooth.y / 240.0, 0.0, 1.0);
            float atmosphereDepth = viewDistance * (1.0 + RF_GROUND_EXTRA_DENSITY * 3.0 * weatherStrength);
            vec2 opticalDepth = originDensity * atmosphereDepth * 5.0 * (1.0 + RF_DENSITY * 5.0 * weatherStrength * weatherStrength * eyeSkyLight);
            vec3 absorption = exp2(-opticalDepth.x * rayleighBeta - opticalDepth.y * rainyMieBeta);
            float air = max(absorption.r, max(absorption.g, absorption.b)) * airAbsorption(viewDistance);
            float bloomFog = exp2(-weatherStrength * weatherStrength * eyeSkyLight * RAIN_BLOOM_FOG_DENSITY * 0.03 * -viewPos.z * exp2(-cameraPosition.y / 2000.0 - WORLD_BASIC_HEIGHT / 2000.0));
            return air < 0.02 && air * bloomFog < 1e-3;
        #else
            return false;
        #endif
    }
#endif

#endif
