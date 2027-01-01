//
//  Sundial's shadow by a single sample (libs/Shadow.glsl), with the light through plants, coloured glass and water. Included
//  for the sun and for the beams of flashlights, as abza/lighting/SoftShadow.glsl
//

// held: the surface is the player's hand or in it
void singleSampleShadow(
    vec3 worldPos, vec3 geoNormal, float NdotL, float smoothness, float porosity,
    float skyLight, float weather, bool held, inout vec3 shadow, inout vec3 subsurfaceScattering
) {
    subsurfaceScattering *= clamp(SUBSERFACE_SCATTERING_STRENTGH * 1e+10, 0.0, 1.0);
    if (weather < 0.999) {
        vec3 sssShadowCoord = worldPosToShadowCoordNoDistort(worldPos);
        float normalFactor = clamp(pow(max(NdotL, 0.0), pow2(1.0 - min(0.3, smoothness))), 0.0, 1.0);
        worldPos += geoNormal * ((length(worldPos) * 2e-3 + 2e-2) * (1.0 + sqrt(max(1.0 - NdotL, 0.0)))) * 4096.0 / realShadowMapResolution;
        vec3 shadowCoord = worldPosToShadowCoord(worldPos);
        NdotL = abs(dot(geoNormal, shadowDirection));
        NdotL = NdotL + (1.0 - NdotL) * clamp(porosity * 255.0 / 191.0 - 64.0 / 191.0, 0.0, 1.0);
        if (any(greaterThan(abs(shadowCoord - vec3(vec2(0.75), 0.5)), vec3(vec2(0.25), 0.5)))) {
            shadow *= skyLight * normalFactor;
            subsurfaceScattering *= skyLight * (1.0 - normalFactor) * NdotL * step(64.5 / 255.0, porosity);
        } else {
            shadowCoord.z -= 4e-5;
            float sssOffsetZ = sssShadowCoord.z - shadowCoord.z;
            float rawShadow = ABZA_SHADOW_OPEN(shadowCoord);
            if (held) {
                rawShadow = min(rawShadow + abzaOwnModelAt(shadowCoord.st), 1.0);
            }
            rawShadow *= normalFactor;
            float subsurfaceScatteringWeight = (1.0 - rawShadow) * NdotL;
            shadow *= vec3(rawShadow);

            if (porosity > 64.5 / 255.0) {
                float shadowDepth = ABZA_SHADOW_DEPTH(shadowCoord.st);
                float opticalDepth = clamp(shadowCoord.z - shadowDepth + sssOffsetZ, 0.0, 1.0);
                const float absorptionScale = SUBSERFACE_SCATTERING_STRENTGH / (191.0);
                float absorptionBeta = -4e+3 * 0.5 * 1.44269502 / max(porosity * absorptionScale * 255.0 - absorptionScale * 64.0, 1e-5) * opticalDepth;

                subsurfaceScattering *= exp2(absorptionBeta) * subsurfaceScatteringWeight;
            }

            #ifdef TRANSPARENT_SHADOW
                vec3 transparentShadowCoord = shadowCoord - vec3(0.5, 0.0, 0.0);
                vec3 transparentShadowColor = pow2(ABZA_SHADOW_GLASS_COLOR(transparentShadowCoord.st));
                float transparentShadowStrength = ABZA_SHADOW_GLASS(transparentShadowCoord);
                transparentShadowColor = mix(transparentShadowColor, vec3(1.0), vec3(transparentShadowStrength));
                shadow *= transparentShadowColor;
                subsurfaceScattering *= transparentShadowColor;
            #endif

            vec3 waterShadowCoord = shadowCoord - vec3(0.0, 0.5, 0.0);
            float lightFactor = 1.0;
            #if defined LIGHT_LEAKING_FIX && !defined END_FLASH
                lightFactor = clamp(skyLight * 10.0 + isEyeInWater, 0.0, 1.0);
            #endif
            vec3 caustic = waterCaustic(waterShadowCoord, worldPos, shadowDirection) * lightFactor;
            shadow *= caustic;
            subsurfaceScattering *= caustic;
        }
    }
}
