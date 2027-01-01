//
//  Sundial's soft shadows (Deferred11): the filter whose edge widens with the distance to what casts the shadow, with the light
//  through plants, and the shadows found on screen. Included once for the sun and, for each beam of a flashlight, once more
//  (abza/lighting/Beam.glsl), under other names: one text, so what changes here changes both. What differs between them
//  are the macros of abza/lighting/SunLookups.glsl and what Beam.glsl puts in place of the sun's names
//

vec3 shadowSpaceSurfaceOffset(vec3 worldOffsetDir) {
    vec3 offset = mat3(shadowModelViewProj0, shadowModelViewProj1, shadowModelViewProj2) * worldOffsetDir;
    offset *= inversesqrt(max(dot(offset.xy, offset.xy), dot(offset, offset) * 0.09)) * 400.0 / shadowDistance / realShadowMapResolution;
    offset.z *= 0.1;
    return offset;
}

void percentageCloserSoftShadow(
    vec3 worldPos, vec3 worldGeoNormal, float NdotL, float viewLength, float smoothness,
    float porosity, float skyLight, float weather, bool held, vec2 noise, inout vec3 shadow, inout vec3 subsurfaceScattering
) {
    subsurfaceScattering *= clamp(SUBSERFACE_SCATTERING_STRENTGH * 1e+10, 0.0, 1.0);
    if (weather < 0.999) {
        vec3 sssShadowCoord = worldPosToShadowCoordNoDistort(worldPos);
        float normalOffsetLen = (viewLength * 2e-3 + 2e-2) * (1.0 + sqrt(max(1.0 - NdotL, 0.0)));
        vec3 normalOffset = mat3(shadowModelViewProj0, shadowModelViewProj1, shadowModelViewProj2) * (worldGeoNormal * normalOffsetLen * 4096.0 / realShadowMapResolution);
        normalOffset.z *= 0.1;

        vec3 basicShadowCoordNoDistort = sssShadowCoord + normalOffset;
        sssShadowCoord = distortShadowCoord(sssShadowCoord - normalOffset);
        float clipLengthInv = inversesqrt(max(dot(basicShadowCoordNoDistort.xy, basicShadowCoordNoDistort.xy), 1e-20));
        float distortFactor = ABZA_SHADOW_MAGNIFIED(clipLengthInv, basicShadowCoordNoDistort);
        vec3 basicShadowCoord = basicShadowCoordNoDistort;
        basicShadowCoord.st = basicShadowCoord.st * 0.25 * distortFactor + 0.75;
        #ifdef ABZA_SHADOW_FADE
            float distortDerivative = distortionStrength / (log(distortionStrength + 1.0) * (distortionStrength / clipLengthInv + 1.0));
        #endif

        float normalFactor = clamp(pow(max(NdotL, 0.0), pow2(1.0 - smoothness * 0.3)), 0.0, 1.0);
        NdotL = abs(dot(worldGeoNormal, shadowDirection));
        NdotL = NdotL + (1.0 - NdotL) * clamp(porosity * 255.0 / 191.0 - 64.0 / 191.0, 0.0, 1.0);

        vec3 offsetDirection1 = cross(worldGeoNormal, shadowDirection);
        vec3 offsetDirection2 = cross(worldGeoNormal, offsetDirection1);
        offsetDirection1 = shadowSpaceSurfaceOffset(offsetDirection1);
        offsetDirection2 = shadowSpaceSurfaceOffset(offsetDirection2);
        basicShadowCoordNoDistort.z -= 2e-5;

        float avgOcclusionDepth = 0.0;
        float depthSum = 0.0;
        float depthSampleRadius = (0.5 + noise.y) * 2.0;
        float offsetX = -depthSampleRadius;
        for (int i = -1; i <= 1; i++) {
            float offsetY = -depthSampleRadius;
            for (int j = -1; j <= 1; j++) {
                vec3 sampleCoord = distortShadowCoord(basicShadowCoordNoDistort + offsetX * offsetDirection1 + offsetY * offsetDirection2);
                float sampleDepth = ABZA_SHADOW_DEPTH(sampleCoord.st);
                if (held) {
                    sampleDepth = mix(sampleDepth, 1.0, abzaOwnModelAt(sampleCoord.st));
                }
                depthSum += sampleDepth;
                avgOcclusionDepth += clamp(sampleCoord.z - sampleDepth, 0.0, 1.0);
                offsetY += depthSampleRadius;
            }
            offsetX += depthSampleRadius;
        }
        if (depthSum < 8.9999 && all(lessThan(abs(basicShadowCoord - vec3(vec2(0.75), 0.5)), vec3(vec2(0.249), 0.5)))) {
            float filterRadius = min(avgOcclusionDepth * 80.0 / 9.0, 4.0) + ABZA_SHADOW_LEAST_BLUR(distortFactor);

            vec3 waterShadowCoord = basicShadowCoord - vec3(0.0, 0.5, 0.0);
            float lightFactor = 1.0;
            #if defined LIGHT_LEAKING_FIX && !defined END_FLASH
                lightFactor = clamp(skyLight * 10.0 + isEyeInWater, 0.0, 1.0);
            #endif
            vec3 caustic = waterCaustic(waterShadowCoord, worldPos, shadowDirection) * lightFactor;
            shadow *= caustic;
            subsurfaceScattering *= caustic;

            noise.x *= PI * 2.0;
            vec2 sampleAngle = vec2(cos(noise.x), sin(noise.x)) * filterRadius;
            float sampleRadius = noise.y * 1.0 / PCSS_SAMPLES + 1e-6;
            bool needSubsurfaceScattering = porosity > 64.5 / 255.0;

            #ifdef ABZA_SHADOW_FADE
                float sssRadius = (0.25 + 0.25 / filterRadius) * distortDerivative;
            #else
                float sssRadius = (0.25 + 0.25 / filterRadius) * distortFactor;
            #endif
            float transparentShadow = 1e-6;
            vec3 transparentShadowColor = vec3(0.0);
            float opticalDepth = 0.0;
            float solidShadow = 0.0;
            for (int i = 0; i < PCSS_SAMPLES; i++) {
                vec2 sampleRotation = sampleRadius * inversesqrt(sampleRadius) * sampleAngle;
                vec3 sampleOffset = sampleRotation.x * offsetDirection1 + sampleRotation.y * offsetDirection2;
                vec3 sampleShadowCoord = distortShadowCoord(basicShadowCoordNoDistort + sampleOffset);
                if (normalFactor > 1e-5) {
                    float sampleSolidShadow = ABZA_SHADOW_OPEN(sampleShadowCoord);
                    if (held) {
                        sampleSolidShadow = min(sampleSolidShadow + abzaOwnModelAt(sampleShadowCoord.st), 1.0);
                    }
                    solidShadow += sampleSolidShadow;
                }

                if (needSubsurfaceScattering) {
                    vec3 sssSampleCoord = sssShadowCoord + vec3(sampleOffset.st * sssRadius, 0.0);
                    float shadowDepth = ABZA_SHADOW_DEPTH(sssSampleCoord.st);
                    opticalDepth += clamp(sssSampleCoord.z - shadowDepth + 1e-4, 0.0, 1.0);
                }

                sampleAngle = goldenRotate * sampleAngle;
                sampleRadius += 1.0 / PCSS_SAMPLES;
                #ifdef TRANSPARENT_SHADOW
                    sampleShadowCoord.x -= 0.5;
                    float sampleTransparentShadow = ABZA_SHADOW_GLASS(sampleShadowCoord);
                    if (sampleTransparentShadow < 1.0) {
                        sampleTransparentShadow = 1.0 - sampleTransparentShadow;
                        vec3 sampleTransparentColor = ABZA_SHADOW_GLASS_COLOR(sampleShadowCoord.st);
                        transparentShadow += sampleTransparentShadow;
                        transparentShadowColor += sampleTransparentColor * sampleTransparentShadow;
                    }
                #endif
            }
            #ifdef TRANSPARENT_SHADOW
                transparentShadowColor /= transparentShadow;
                transparentShadow /= PCSS_SAMPLES;
                transparentShadowColor *= transparentShadowColor;
                transparentShadowColor = mix(vec3(1.0), transparentShadowColor, vec3(transparentShadow));
                shadow *= transparentShadowColor;
                subsurfaceScattering *= transparentShadowColor;
            #endif

            solidShadow *= normalFactor / PCSS_SAMPLES;
            if (needSubsurfaceScattering && SUBSERFACE_SCATTERING_STRENTGH > 0.0) {
                const float absorptionScale = SUBSERFACE_SCATTERING_STRENTGH / (191.0);
                float absorptionBeta = -4e+3 * 0.5 * 1.44269502 / max(porosity * absorptionScale * 255.0 - absorptionScale * 64.0, 1e-5) * opticalDepth / PCSS_SAMPLES;
                #ifdef ABZA_SHADOW_FADE
                    float fade = clamp(viewLength / 16.0 - shadowDistance / 16.0, 0.0, 1.0);
                    subsurfaceScattering *= mix(
                        exp2(absorptionBeta) * (1.0 - solidShadow) * NdotL,
                        skyLight * (1.0 - normalFactor) * NdotL * step(64.5 / 255.0, porosity),
                        fade
                    );
                #else
                    subsurfaceScattering *= exp2(absorptionBeta) * (1.0 - solidShadow) * NdotL;
                #endif
            }
            shadow *= solidShadow;
        }
        else {
            shadow *= skyLight * normalFactor;
            subsurfaceScattering *= skyLight * (1.0 - normalFactor) * NdotL * step(64.5 / 255.0, porosity);
        }
    }
}

float screenSpaceShadow(vec3 viewPos, float NdotL, float viewLength, float porosity, vec2 noise, float handOffset) {
    vec4 originProjPos = vec4(vec3(gbufferProjection[0].x, gbufferProjection[1].y, gbufferProjection[2].z) * viewPos, -viewPos.z);
    originProjPos.z += gbufferProjection[3].z;
    originProjPos.xy += gbufferProjection[2].xy * viewPos.z;
    vec4 projDirection = vec4(vec3(gbufferProjection[0].x, gbufferProjection[1].y, gbufferProjection[2].z) * viewShadowDirection, -viewShadowDirection.z);
    projDirection.xy += gbufferProjection[2].xy * viewShadowDirection.z;
    #ifdef TAA
        originProjPos.xy += taaOffset * originProjPos.w;
        projDirection.xy += taaOffset * projDirection.w;
    #endif
    float projScale = 0.5 / originProjPos.w;
    vec4 originCoord = vec4(originProjPos.xyz * projScale + 0.5, 0.0);

    float traceLength = projIntersectionScreenEdge(originProjPos, projDirection);
    vec4 targetProjPos = originProjPos + projDirection * traceLength;
    float targetProjScale = 0.5 / targetProjPos.w;
    vec4 targetCoord = vec4(targetProjPos.xyz * targetProjScale + 0.5, 0.0);

    #ifdef LOD
        projDirection.z = viewShadowDirection.z * projLod()[2].z;
        float originProjDepthLod = viewPos.z * projLod()[2].z + projLod()[3].z;
        originCoord.w = originProjDepthLod * projScale + 0.5;
        targetCoord.w = (originProjDepthLod + projDirection.z * traceLength) * targetProjScale + 0.5;
    #endif

    vec4 stepSize = targetCoord - originCoord;
    stepSize *= inversesqrt(dot(stepSize.xy, stepSize.xy));
    originCoord += stepSize * max(texelSize.x, texelSize.y) * 1.5;

    float shadow = 1.0;
    float stepScale = 1.0;
    float porosityScale = (1.0 - clamp(porosity - 0.25, 0.0, 1.0));
    stepSize *= 0.003 * 12.0 / SCREEN_SPACE_SHADOW_SAMPLES;

    targetCoord = originCoord + stepSize * SCREEN_SPACE_SHADOW_SAMPLES;
    #if SR_ENABLE
        originCoord.st *= renderScale;
        targetCoord.st *= renderScale;
        stepSize.st *= renderScale;
    #endif
    vec3 targetViewPos = screenToViewPos(targetCoord.xy, targetCoord.z);
    #ifdef LOD
        if (targetCoord.z >= 1.0) {
            targetViewPos = screenToViewPosLod(targetCoord.xy, targetCoord.w);
        }
    #endif
    const float absorptionScale = SUBSERFACE_SCATTERING_STRENTGH / (191.0);
    vec3 viewPosDiff = targetViewPos - viewPos;
    float absorptionBeta = -0.5 / (max(porosity * absorptionScale * 255.0 - absorptionScale * 64.0, 1e-5) * inversesqrt(dot(viewPosDiff, viewPosDiff)));
    float absorption = exp2(absorptionBeta * porosityScale * 0.5) * step(0.25, porosity) * (1.0 - clamp(NdotL * 10.0, 0.0, 1.0) * porosityScale) + 1.0;
    float shadowWeight = clamp(1.0 - abs(NdotL) * 10.0, 0.0, 1.0) * clamp(1.0 - 1.1 / viewLength / shadowDistance, 0.0, 1.0);

    vec4 sampleCoord = originCoord + noise.x * stepSize;
    sampleCoord.zw -= 2e-7;

    float maximumThickness = 0.0005 * viewLength + 0.03 * handOffset;
    float maximumThicknessLod = 0.5 * viewLength;
    sampleCoord.zw -= vec2(maximumThickness, maximumThicknessLod);

    for (int i = 0; i < SCREEN_SPACE_SHADOW_SAMPLES; i++) {
        if (any(greaterThan(floatBitsToUint(sampleCoord.xy), floatBitsToUint(screenEdge))) || shadow < 0.01) {
            break;
        }
        uint sampleBits = texelFetch(colortex6, ivec2(sampleCoord.st * screenSize), 0).r;
        float sampleDepth = uintBitsToFloat(sampleBits);
        bool hit;
        #ifdef LOD
            if (sampleDepth < 0.0) {
                #ifdef ABZA_FAR_TERRAIN
                    // Far terrain doesn't take part in screen-space shadows (the far shadow map shades it)
                    hit = false;
                #else
                    hit = abs(sampleCoord.w + sampleDepth) < maximumThicknessLod && sampleDepth > -1.0;
                #endif
            }
            else
        #endif
        {
            sampleDepth -= handOffset;
            hit = abs(sampleCoord.z - sampleDepth) < maximumThickness && sampleDepth < 1.0 && (sampleBits & 1u) == 0u;
            if (hit) {
                vec2 sampleTexelCoord = sampleCoord.xy * screenSize + 0.5;
                vec2 sampleTexel = floor(sampleTexelCoord);
                vec4 sh = uintBitsToFloat(textureGather(colortex6, sampleTexel * texelSize, 0));
                sh -= handOffset;
                vec2 fpc = sampleTexelCoord - sampleTexel;
                vec2 x = mix(sh.wx, sh.zy, vec2(fpc.x));
                float sampleDepth = mix(x.x, x.y, fpc.y);
                hit = abs(sampleCoord.z - sampleDepth) < maximumThickness;
            }
        }
        shadow *= clamp(absorption - float(hit), 0.0, 1.0);
        sampleCoord += stepSize;
    }

    return clamp(mix(shadow, 1.0, shadowWeight), 0.0, 1.0);
}
