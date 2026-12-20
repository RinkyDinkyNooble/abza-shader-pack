//
//  ABZA Shader: volumetric light and fog: Sundial's march (Composite5's full-resolution light) and the half-resolution
//  light (composite5_a, blended in by Composite5), which also marches over the mod's far terrain with its shadow
//

// The march over the far terrain with its shadow (ABZA_FAR_LIGHT_SHAFTS), in the half-resolution light only
#if defined ABZA_FAR_LIGHT_SHAFTS && defined ABZA_HALF_RES_VL
    #define ABZA_VL_FAR_SHAFTS
#endif

#include "/abza/sky/VolumetricBuffers.glsl"
#include "/abza/sky/WorldFog.glsl"
#include "/abza/sky/WorldAir.glsl"
#include "/abza/liquids/EyeWater.glsl"

#ifdef ABZA_COMPANION_CLOUDS
    // The pack's own cloud shadow (libs/Cloud.glsl's cloudShadow without Shaders Companion's clouds)
    float abzaCloudShadowOwn(vec3 worldPos, vec3 shadowDir) {
        #if CLOUD_TYPE == 1
            return cloudShadowBlocky(worldPos, shadowDir);
        #elif CLOUD_TYPE == 2
            return abzaSundialCloudShadow(worldPos, shadowDir);
        #else
            return 1.0;
        #endif
    }
#endif

// A view ray the light and fog are marched along: its direction and how far the march goes (abzaVLMarchLength); where it ends,
// the sky light (0 to 1) of the surface there and its distance in blocks (1e6 for the sky); the clouds on it, their mean and
// first-hit distances and cover. With ABZA_VL_FAR_SHAFTS the far terrain's shadow on it (abzaMarchFarShadow): from the far
// shadow map, or the stretch of the ray in it (blocks from the camera), none by default
struct AbzaMarchRay {
    vec3 dir;
    float marchLength;
    float endLight;
    float endBlocks;
    vec3 clouds;
    bool farShadowMap;
    vec2 farShade;
};

// Where along the ray the light of the marches so far (abzaVolumetricLight) comes from: each sample's light times its
// distance in blocks, and its light
vec2 abzaVLWhence = vec2(0.0);

void abzaVLFrom(vec3 light, float rayDistance) {
    float strength = dot(light, vec3(1.0));
    abzaVLWhence += vec2(strength * rayDistance, strength);
}

float abzaVolumetricFogDensity(vec3 position) {
    position += cameraPosition;
    float heightClamp = pow2(2.0 / VOLUMETRIC_FOG_THICKNESS * position.y - 2.0 * VOLUMETRIC_FOG_CENTER_HEIGHT / VOLUMETRIC_FOG_THICKNESS);
    float density = 0.0;
    if (heightClamp < 1.0) {
        vec3 wind = vec3(2.0, 0.0, 1.0) * frameTimeCounter / VOLUMETRIC_FOG_SCALE * 0.001 * VOLUMETRIC_FOG_SPEED ;
        vec3 fogPosition = position / VOLUMETRIC_FOG_SCALE * 0.001 + wind;

        const float weights = (1.0 - pow(VOLUMETRIC_FOG_OCTAVE_FADE, VOLUMETRIC_FOG_OCTAVES)) / (1.0 - VOLUMETRIC_FOG_OCTAVE_FADE);
        float weight = 1.0 / weights;
        for (int i = 0; i < VOLUMETRIC_FOG_OCTAVES; i++) {
            density += smooth3DNoise(fogPosition) * weight;
            fogPosition = fogPosition * VOLUMETRIC_FOG_OCTAVE_SCALE + wind;
            weight *= VOLUMETRIC_FOG_OCTAVE_FADE;
        }
        density = clamp(pow2(density) + VOLUMETRIC_FOG_AMOUNT - 1.0 - VOLUMETRIC_FOG_AMOUNT * heightClamp, 0.0, 1.0);
    }
    return density;
}

vec3 abzaVLAbsorptionBeta() {
    if (isEyeInWater == 1) {
        return waterAbsorptionBeta + 0.003;
    }
    return vec3(blindnessFactor + 0.003);
}

// How far the march goes at most by what the water, or blindness in the air, swallows
float abzaVLSight(vec3 absorptionBeta) {
    return min(64.0 * inversesqrt(dot(absorptionBeta, absorptionBeta) + 1e-6), 5000.0 * exp(-6.0 * length(absorptionBeta)));
}

// How high the march goes over terrain that reaches so far
float abzaVLHeight(float reach) {
    return min(reach, max(cameraPosition.y + 64.0, 320.0 - cameraPosition.y) * 2.0) + 32.0;
}

// Distance along a view ray to the edge of what lies within so many blocks sideways and up and down
float abzaVLReach(vec3 worldDir, float horizontal, float vertical) {
    float worldDirY2 = worldDir.y * worldDir.y;
    return horizontal * vertical * inversesqrt(pow2(horizontal) * worldDirY2 + pow2(vertical) * (1.0 - worldDirY2));
}

// Length of the march along a view ray that reaches a surface (or the sky) at rayLength: as far as the chunk terrain, and over
// the far terrain where the march has the samples for it, with a far part of its own (ABZA_VL_FAR_SHAFTS) or the world-space
// fog's steps, which grow with distance. Between the even steps of one march over all of it the light shafts near the camera
// would be lost
float abzaVLMarchLength(vec3 worldDir, float rayLength) {
    float horizontal = far + 32.0;
    float vertical = abzaVLHeight(far);
    #ifdef LOD
        #if defined ABZA_VL_FAR_SHAFTS || !defined ABZA_FAR_TERRAIN
            horizontal = lodRenderDistance() * 1.1;
        #elif defined ABZA_WORLD_FOG
            if (isEyeInWater == 0 && abzaWorldFogStart()) {
                horizontal = lodRenderDistance() * 1.1;
            }
        #endif
        #ifdef ABZA_VL_FAR_SHAFTS
            // Down to the far terrain below
            vertical = worldDir.y < 0.0 ? abzaVLHeight(lodRenderDistance()) : vertical;
        #endif
    #endif
    return min(min(abzaVLReach(worldDir, horizontal, vertical), abzaVLSight(abzaVLAbsorptionBeta())), rayLength);
}

// The ray of a pixel whose nearest surface lies rayLength blocks away (toSky: none does) with sky light endLight. Under water
// the march ends with the water
AbzaMarchRay abzaMarchRay(ivec2 texel, vec3 worldDir, float rayLength, bool toSky, float endLight, vec3 clouds) {
    float lit = isEyeInWater == 1 ? min(rayLength, abzaEyeWaterReach(texel)) : rayLength;
    return AbzaMarchRay(worldDir, abzaVLMarchLength(worldDir, lit), toSky ? 1.0 : endLight, toSky ? 1.0e6 : rayLength, clouds, false, vec2(3.0e37));
}

#ifdef ABZA_VL_FAR_SHAFTS
    #include "/abza/far/FarShadow.glsl"

    // The march in two parts with the far terrain's shadow (abzaVolumetricLight), in the half-resolution pass
    // (composite5_a) and Composite5's full-resolution fallback at edges alike

    // Samples of the march past the chunk terrain's reach, toward far terrain or the sky
    #define ABZA_VL_FAR_SAMPLES 6
    // Screen steps of the far terrain's shadow test
    #define ABZA_FAR_SHAFT_STEPS 12

    // The near part of a march of marchLength: as far as the march reaches without far terrain (the chunk terrain's far
    // plane), sampled as without far terrain
    float abzaVLNearLength(vec3 worldDir, float marchLength) {
        return min(marchLength, abzaVLReach(worldDir, far + 32.0, abzaVLHeight(far)));
    }

    // The stretch of the view ray through a screen coordinate (blocks from the camera, x to y) in the shadow of far
    // terrain on screen. The shadow rays of the view ray's points all lie on one screen line, from the coordinate toward
    // the light (or away from its opposite point when it is behind the camera); a far texel on that line at distance D
    // shades the points whose shadow ray passes behind it, up to half D behind it. noise: 0 to 1, offsets the steps.
    vec2 abzaFarShaftRange(vec2 coord, vec3 viewDir, float noise) {
        vec2 range = vec2(3.0e37, 0.0);
        vec3 viewLight = mat3(gbufferModelView) * shadowDirection;
        float sinViewLight = length(cross(viewDir, viewLight));
        if (!abzaFarDrawn() || sinViewLight < 1e-4) {
            return vec2(3.0e37);
        }
        // The screen line: the projection of a short step from the view ray toward the light
        vec4 clipFrom = gbufferProjection * vec4(viewDir, 1.0);
        vec4 clipTo = gbufferProjection * vec4(viewDir + viewLight * 1e-2, 1.0);
        vec2 lineDir = clipTo.xy / clipTo.w - clipFrom.xy / clipFrom.w;
        float lineDirLength = length(lineDir);
        if (lineDirLength < 1e-7) {
            return vec2(3.0e37);
        }
        lineDir /= lineDirLength;
        // From a few pixels out (past this pixel's own surface) to the light's own screen point when it is in front, else
        // to the screen's edge
        vec2 edge = abs(mix(-coord, 1.0 - coord, step(0.0, lineDir))) / max(abs(lineDir), vec2(1e-6));
        float lineEnd = min(edge.x, edge.y);
        if (viewLight.z < 0.0) {
            vec4 clipLight = gbufferProjection * vec4(viewLight, 0.0);
            vec2 lightCoord = clipLight.xy / clipLight.w;
            #ifdef TAA
                lightCoord += taaOffset;
            #endif
            lineEnd = min(lineEnd, length(lightCoord * 0.5 + 0.5 - coord));
        }
        float lineStart = 2.5 * texelSize.x;
        if (lineEnd <= lineStart) {
            return vec2(3.0e37);
        }
        mat4 projectionInverse = abzaFarProjectionInverse();
        for (int i = 0; i < ABZA_FAR_SHAFT_STEPS; i++) {
            vec2 sampleCoord = coord + lineDir * (lineStart + (lineEnd - lineStart) * (float(i) + noise) / float(ABZA_FAR_SHAFT_STEPS));
            if (textureLod(depthtex1, sampleCoord, 0.0).r < 1.0) {
                continue;
            }
            float depth = textureLod(scFarDepth, sampleCoord, 0.0).r;
            if (depth >= 1.0) {
                continue;
            }
            vec3 projPos = vec3(sampleCoord, depth) * 2.0 - 1.0;
            #ifdef TAA
                projPos.xy -= taaOffset;
            #endif
            #if SR_ENABLE
                projPos.xy = projPos.xy * upscaleRatio + upscaleRatio - 1.0;
            #endif
            vec3 sampleViewPos = vec3(vec2(projectionInverse[0].x, projectionInverse[1].y) * projPos.xy + projectionInverse[3].xy, projectionInverse[3].z);
            sampleViewPos /= projectionInverse[2].w * projPos.z + projectionInverse[3].w;
            float sampleDistance = length(sampleViewPos);
            // Where along the view ray a point's shadow ray reaches this texel's distance on this line
            float shadedFrom = sampleDistance * length(cross(sampleViewPos / sampleDistance, viewLight)) / sinViewLight;
            range = vec2(min(range.x, shadedFrom), max(range.y, 1.5 * shadedFrom));
        }
        return range.y > 0.0 ? range : vec2(3.0e37);
    }

    // The share of sunlight at a point of the view ray (blocks from the camera; samplePos in player space) outside the far
    // terrain's shadow. From the far shadow map, a point the shadow map reaches leaves out casters within 64 blocks toward
    // the light (the shadow map holds those)
    float abzaFarShaftLight(AbzaMarchRay ray, float rayDistance, vec3 samplePos) {
        #ifdef ABZA_FAR_SHADOW_MAP
            if (ray.farShadowMap) {
                vec3 shadowCoord = worldPosToShadowCoordNoDistort(samplePos);
                return abzaFarShadowPoint(samplePos, all(lessThan(abs(shadowCoord.xy), vec2(1.0))) ? 64.0 : 0.5);
            }
        #endif
        vec2 range = ray.farShade;
        return 1.0 - clamp((rayDistance - range.x) / (0.1 * range.x) + 1.0, 0.0, 1.0) * clamp((range.y - rayDistance) / (0.1 * range.y) + 1.0, 0.0, 1.0);
    }
#endif

// Finds the far terrain's shadow on a ray: from the far shadow map when it is ready, else on screen, from the ray's coordinate
// and view direction (noise 0 to 1)
void abzaMarchFarShadow(inout AbzaMarchRay ray, vec2 coord, vec3 viewDir, float noise) {
    #ifdef ABZA_VL_FAR_SHAFTS
        #ifdef ABZA_FAR_SHADOW_MAP
            ray.farShadowMap = abzaFarShadowReady();
            if (!ray.farShadowMap)
        #endif
        ray.farShade = abzaFarShaftRange(coord, viewDir, fract(noise + 0.618034));
    #endif
}

#if defined SHADOW_AND_SKY || defined END_FLASH
#ifdef ABZA_VL_FAR_SHAFTS
    // The march's far part, from start to end along the view ray (past abzaVLNearLength): abzaVolumetricLight's loop with
    // ABZA_VL_FAR_SAMPLES samples, the shadow map's solid shadow only, and the far terrain's shadow.
    // Returns that part's light scattered toward the camera (rgb) and its fog transmittance (a).
    vec4 abzaVLFarPart(AbzaMarchRay ray, float start, float end, float noise, float basicWeight, vec3 absorptionBeta,
                       float airScattering, float volumetricFogScattering) {
        vec3 worldDir = ray.dir;
        vec4 result = vec4(0.0, 0.0, 0.0, 1.0);
        float stepLength = (end - start) / float(ABZA_VL_FAR_SAMPLES);
        float sampleDistance = start + stepLength * (noise + float(ABZA_VL_FAR_SAMPLES) - 1.0);
        #if defined ABZA_COMPANION_CLOUDS && defined SHADOW_AND_SKY && defined CLOUD_SHADOW
            // Shaders Companion's cloud shadow at the part's two ends, in between interpolated
            bool abzaVLCompanion = abzaCompanionClouds();
            vec2 abzaVLCloudEnds = vec2(1.0);
            if (abzaVLCompanion) {
                abzaCCShadowFootprint = ABZA_CC_SHADOW_VL_FOOTPRINT;
                abzaCCShadowCameraClimate = true;
                vec3 origin = gbufferModelViewInverse[3].xyz;
                abzaVLCloudEnds = vec2(cloudShadow(origin + worldDir * sampleDistance, shadowDirection),
                                       cloudShadow(origin + worldDir * (sampleDistance - stepLength * float(ABZA_VL_FAR_SAMPLES - 1)), shadowDirection));
            }
        #endif
        basicWeight *= stepLength;
        vec3 rayAbsorption = exp2(-absorptionBeta * 1.44269502 * (sampleDistance + stepLength)) * basicWeight * 0.02;
        #if defined LIGHT_LEAKING_FIX && !defined END_FLASH
            rayAbsorption *= pow(clamp(eyeBrightnessSmooth.y / 240.0 + 1e-4 + float(isEyeInWater == 1), 0.0, 1.0), exp(-0.5 * stepLength));
        #endif
        if (isEyeInWater == 1) {
            rayAbsorption *= waterScattering;
        }
        vec3 stepAbsorption = exp2(absorptionBeta * stepLength * 1.44269502);
        vec3 skyScattering = abzaSkyFill(skyColorUp, sunColor, 1.0, weatherStrength) * abzaSkyFillWeather(weatherStrength) * eyeBrightnessSmooth.y / 1000.0;
        vec3 mistTint = abzaMistTint();
        float fogStep = stepLength * -0.01 * 1.44269502 / max(1e-5, basicWeight);

        for (int i = 0; i < ABZA_VL_FAR_SAMPLES; i++) {
            vec3 samplePos = gbufferModelViewInverse[3].xyz + worldDir * sampleDistance;
            vec3 singleLight = vec3(abzaFarShaftLight(ray, sampleDistance, samplePos));
            vec3 sampleShadowCoord = worldPosToShadowCoord(samplePos);
            if (all(lessThan(abs(sampleShadowCoord - vec3(vec2(0.75), 0.5)), vec3(vec2(0.25), 0.5)))) {
                singleLight *= textureLod(shadowtex0, sampleShadowCoord, 0.0);
            }
            #ifdef SHADOW_AND_SKY
                #ifdef CLOUD_SHADOW
                    if (dot(singleLight, vec3(1.0)) > 0.0) {
                        #ifdef ABZA_COMPANION_CLOUDS
                            singleLight *= abzaVLCompanion ? mix(abzaVLCloudEnds.x, abzaVLCloudEnds.y, float(i) / float(ABZA_VL_FAR_SAMPLES - 1))
                                                           : abzaCloudShadowOwn(samplePos, shadowDirection);
                        #else
                        singleLight *= cloudShadow(samplePos, shadowDirection);
                        #endif
                    }
                #endif
                singleLight *= sunColor * (1.0 - (1.0 - exp2(-RF_DENSITY * 4.0)) * weatherStrength) * SUNLIGHT_BRIGHTNESS;
            #else
                singleLight *= SUNLIGHT_BRIGHTNESS * endFlashIntensity * vec3(0.5, 0.2, 0.8);
            #endif
            #if defined VOLUMETRIC_FOG && defined SHADOW_AND_SKY
                float sampleVolumetricFogDensity = abzaVolumetricFogDensity(samplePos) * volumetricFogScattering;
                singleLight *= sampleVolumetricFogDensity * 5.0 * mistTint + airScattering;
                singleLight += sampleVolumetricFogDensity * skyScattering * mistTint;
                result *= exp2(fogStep * sampleVolumetricFogDensity);
            #else
                singleLight *= airScattering;
            #endif
            rayAbsorption *= stepAbsorption;
            result.rgb += singleLight * rayAbsorption;
            abzaVLFrom(singleLight * rayAbsorption, sampleDistance);
            sampleDistance -= stepLength;
        }
        return result;
    }
#endif

#if defined ABZA_WORLD_FOG && defined SHADOW_AND_SKY && defined VOLUMETRIC_LIGHT
    // Samples of the world-space fog's march, and of the fog of rain past its end
    #define ABZA_WF_SAMPLES (VL_SAMPLES + 3)
    #define ABZA_WF_TAIL_SAMPLES 3

    // The share of sunlight that reaches a point of the view ray (player space, rayDistance blocks along it), with sky light
    // skyLight there: past the shadow map a place the sky doesn't light gets no sun either
    vec3 abzaWorldFogSun(AbzaMarchRay ray, vec3 samplePos, float rayDistance, float skyLight) {
        vec3 light = vec3(1.0);
        #ifdef ABZA_VL_FAR_SHAFTS
            light *= abzaFarShaftLight(ray, rayDistance, samplePos);
        #endif
        vec3 shadowCoord = worldPosToShadowCoord(samplePos);
        if (all(lessThan(abs(shadowCoord - vec3(vec2(0.75), 0.5)), vec3(vec2(0.25), 0.5)))) {
            light *= textureLod(shadowtex0, shadowCoord, 0.0);
            #ifdef TRANSPARENT_SHADOW
                if (light.x > 0.0) {
                    shadowCoord.xy += vec2(-0.5, 0.0);
                    float glass = textureLod(shadowtex0, shadowCoord, 0.0);
                    if (glass < 1.0) {
                        light *= mix(pow2(textureLod(shadowcolor0, shadowCoord.st, 0.0).rgb), vec3(1.0), vec3(glass));
                    }
                }
            #endif
        }
        else {
            light *= smoothstep(0.0, 0.3, skyLight);
        }
        return light;
    }

    // The light shafts, the world-space fog and the fog of rain along a view ray in the air, from the camera out: short steps
    // near the camera, longer ones with distance, so the near field's walls and cave mouths are met finely. As
    // abzaVolumetricLight over result.
    vec4 abzaWorldFogMarch(AbzaMarchRay ray, float noise, vec4 result) {
        vec3 worldDir = ray.dir;
        float marchLength = ray.marchLength;
        vec3 origin = gbufferModelViewInverse[3].xyz;
        float LdotV = dot(worldDir, shadowDirection);
        float lowSun = pow(clamp(1.0 - shadowDirection.y, 0.0, 1.0), 5.0);
        float airDensity = clamp(exp(-(cameraPosition.y + WORLD_BASIC_HEIGHT) / 1200.0), 0.0, 1.0);
        // Light the clear air scatters per block (Sundial's light shafts)
        vec3 airLight = sunColor * SUNLIGHT_BRIGHTNESS *
            (0.02 * VL_STRENGTH * airDensity * mix(NOON_VL_STRENGTH, MORNING_VL_STRENGTH, lowSun) * miePhase(LdotV, 0.6, 0.36));
        // abzaVLAbsorptionBeta in the air
        float airBeta = blindnessFactor + 0.003;
        abzaWorldFogLight(worldDir);
        vec2 cabin = abzaWorldFogCabin(origin, worldDir);
        float cover = ray.clouds.z * abzaCloudShare(ray.clouds.xy, max(ray.endBlocks, marchLength));
        // Before clouds the light of the surface behind them doesn't count
        float endLight = mix(ray.endLight, 1.0, cover);

        const float NEAR = 4.0;
        float growth = log(marchLength / NEAR + 1.0) / float(ABZA_WF_SAMPLES);
        float stepStart = 0.0;
        float cloudLight = 1.0;
        vec3 light = vec3(0.0);
        float through = 1.0;
        // The fog's transmittance up to the clouds, and the weather there
        float cloudThrough = 1.0;
        float cloudWeather = 0.0;
        // Clouds' shadows are wide: one for every three samples
        #if defined CLOUD_SHADOW && VL_SAMPLES <= 8
            // Read before the march, the nearest one first in cloudLights
            vec4 cloudLights = vec4(0.0);
            for (int i = (ABZA_WF_SAMPLES - 1) / 3; i >= 0; i--) {
                float rayDistance = NEAR * (exp(growth * (float(i * 3) + noise)) - 1.0);
                cloudLights = vec4(cloudShadow(origin + worldDir * rayDistance, shadowDirection), cloudLights.xyz);
            }
        #endif
        for (int i = 0; i < ABZA_WF_SAMPLES && through > 0.01; i++) {
            float stepEnd = NEAR * (exp(growth * float(i + 1)) - 1.0);
            float rayDistance = NEAR * (exp(growth * (float(i) + noise)) - 1.0);
            float stepLength = stepEnd - stepStart;
            // The part of the step outside the cabin
            float fogLength = stepLength - max(min(stepEnd, cabin.y) - max(stepStart, cabin.x), 0.0);
            vec3 samplePos = origin + worldDir * rayDistance;
            abzaWFPick = fract(noise * 5.0 + float(i) * 0.618034);
            vec4 land = abzaWorldFogLand(samplePos);
            vec4 place = abzaWorldFogPlace(samplePos, land.y, endLight, marchLength - rayDistance);
            #ifdef CLOUD_SHADOW
                if (i % 3 == 0) {
                    #if VL_SAMPLES <= 8
                        cloudLight = cloudLights.x;
                        cloudLights = cloudLights.yzww;
                    #else
                        cloudLight = cloudShadow(samplePos, shadowDirection);
                    #endif
                }
            #endif
            vec3 sun = abzaWorldFogSun(ray, samplePos, rayDistance, place.x) * cloudLight;
            // What of this step's fog the clouds before it leave
            float weather = wetness * land.w;
            float seen = cover > 0.0 ? through * (1.0 - cover * (1.0 - ABZA_RAIN_IN_CLOUD * weather) * abzaCloudShare(ray.clouds.xy, rayDistance)) : through;
            vec4 fog = abzaWorldFogScatter(samplePos, land, place, sun, stepLength, abs(worldDir.y) * stepLength);
            vec3 before = light;
            // (the step's blocks of lit air, fewer where rain hides them within the step)
            float airLength = abzaWFRain * stepLength > 1e-3 ? (1.0 - exp(-abzaWFRain * stepLength)) / abzaWFRain : stepLength;
            light += through * airLength * exp(-airBeta * rayDistance) * airLight * (1.0 - ABZA_RAIN_DIM * weather) * sun;
            if (cover > 0.0 && ray.clouds.x >= stepStart) {
                cloudThrough = through * exp(-fog.a * fogLength * min((ray.clouds.x - stepStart) / stepLength, 1.0));
                cloudWeather = weather;
            }
            if (fog.a > 0.0) {
                float kept = exp(-fog.a * fogLength);
                light += seen * (1.0 - kept) * airAbsorption(rayDistance) * fog.rgb / fog.a;
                through *= kept;
            }
            abzaVLFrom(light - before, rayDistance);
            stepStart = stepEnd;
        }
        #ifdef ABZA_WORLD_AIR
            // The fog of rain from the march's end to the surface, or up to its top; none where blindness ended the march
            float tailEnd = min(ray.endBlocks, ABZA_FOG_MAP_REACH);
            if (worldDir.y > 0.0) {
                tailEnd = min(tailEnd, (ABZA_RAIN_TOP - cameraPosition.y) / worldDir.y);
            }
            if (wetness >= ABZA_WEATHER_LEAST && through > 0.01 && tailEnd > marchLength + 1.0 && marchLength < 0.99 * abzaVLSight(abzaVLAbsorptionBeta())) {
                float tailGrowth = log(tailEnd / max(marchLength, 1.0)) / float(ABZA_WF_TAIL_SAMPLES);
                stepStart = marchLength;
                for (int i = 0; i < ABZA_WF_TAIL_SAMPLES; i++) {
                    float stepEnd = max(marchLength, 1.0) * exp(tailGrowth * float(i + 1));
                    float rayDistance = max(marchLength, 1.0) * exp(tailGrowth * (float(i) + noise));
                    vec3 samplePos = origin + worldDir * rayDistance;
                    float weather = wetness * abzaWorldFogLand(samplePos).w;
                    float rain = abzaRainExtinction(samplePos.y + cameraPosition.y, weather);
                    if (cover > 0.0 && ray.clouds.x >= stepStart) {
                        cloudThrough = through * exp(-rain * (min(ray.clouds.x, stepEnd) - stepStart));
                        cloudWeather = weather;
                    }
                    float kept = exp(-rain * (stepEnd - stepStart));
                    float hidden = cover * (1.0 - ABZA_RAIN_IN_CLOUD * weather) * abzaCloudShare(ray.clouds.xy, rayDistance);
                    vec3 rainLight = through * (1.0 - hidden) * (1.0 - kept) * airAbsorption(rayDistance) * abzaRainLight(abzaWFAirLight, weather);
                    light += rainLight;
                    abzaVLFrom(rainLight, rayDistance);
                    through *= kept;
                    stepStart = stepEnd;
                }
            }
        #endif
        if (cover > 0.0) {
            through = mix(through, cloudThrough, cover * (1.0 - ABZA_RAIN_IN_CLOUD * cloudWeather));
        }
        abzaWorldFogClose(light, through);
        return vec4(result.rgb * through + light, result.a * through);
    }
#endif

// Sundial's volumetric light and fog march (Composite5) for one view ray from the eye, over result: the
// light behind the march (rgb) and its fog transmittance (a). From (0, 0, 0, 1) it returns the light scattered toward
// the camera and the transmittance, for color * a + rgb; from (color, 1) the colour with the light over it (rgb), as
// Sundial's march adds it. Uses the shadow functions of libs/Shadow.glsl, defined only with SHADOW_AND_SKY or
// END_FLASH.
vec4 abzaVolumetricLight(AbzaMarchRay ray, float noise, vec4 result) {
    if (isEyeInWater >= 2) {
        return result;
    }
    #if defined ABZA_WORLD_FOG && defined SHADOW_AND_SKY && defined VOLUMETRIC_LIGHT
        if (isEyeInWater == 0 && abzaWorldFogStart()) {
            return abzaWorldFogMarch(ray, noise, result);
        }
    #endif
    vec3 worldDir = ray.dir;
    float marchLength = ray.marchLength;
    float basicWeight = 1.0;
    vec3 absorptionBeta = abzaVLAbsorptionBeta();
    float LdotV = dot(worldDir, shadowDirection);
    float volumetricFogScattering = 0.0;
    float airScattering = VL_STRENGTH;
    if (isEyeInWater == 1) {
        basicWeight *= 10.0 * WATER_VL_STRENGTH;
        airScattering *= rayleighPhase(LdotV);
    }
    else {
        #ifdef SHADOW_AND_SKY
            float timeStrength = pow(clamp(1.0 - shadowDirection.y, 0.0, 1.0), 5.0);
            float timeVLStrength = (timeStrength * (MORNING_VL_STRENGTH - NOON_VL_STRENGTH) + NOON_VL_STRENGTH);
            float heightDensity = clamp(exp(-(cameraPosition.y + WORLD_BASIC_HEIGHT) / 1200.0), 0.0, 1.0);
            basicWeight *= timeVLStrength * heightDensity;
            volumetricFogScattering = heightDensity * VOLUMETRIC_FOG_DENSITY * (timeStrength * (VOLUMETRIC_FOG_MORNING_DENSITY - VOLUMETRIC_FOG_NOON_DENSITY) + VOLUMETRIC_FOG_NOON_DENSITY);
            volumetricFogScattering *= mix(ABZA_MIST_DRY, ABZA_MIST_WET, abzaHumidity);
        #endif

        airScattering *= miePhase(LdotV, 0.6, 0.36);
    }

    #ifdef ABZA_VL_FAR_SHAFTS
        // The far part first, then the near part as without far terrain, in front of it
        float nearLength = abzaVLNearLength(worldDir, marchLength);
        if (marchLength > nearLength + 1.0) {
            vec4 farPart = abzaVLFarPart(ray, nearLength, marchLength, noise, basicWeight, absorptionBeta, airScattering, volumetricFogScattering);
            result = vec4(result.rgb * farPart.a + farPart.rgb, result.a * farPart.a);
        }
        marchLength = nearLength;
    #endif

    float stepLength = marchLength / VL_SAMPLES;
    vec3 stepSize = worldDir * stepLength;
    vec3 samplePos = gbufferModelViewInverse[3].xyz + stepSize * (noise + VL_SAMPLES - 1.0);
    #if defined ABZA_COMPANION_CLOUDS && defined SHADOW_AND_SKY && defined CLOUD_SHADOW
        // Shaders Companion's cloud shadow at the march's two ends, in between interpolated
        bool abzaVLCompanion = abzaCompanionClouds();
        vec2 abzaVLCloudEnds = vec2(1.0);
        if (abzaVLCompanion) {
            abzaCCShadowFootprint = ABZA_CC_SHADOW_VL_FOOTPRINT;
            abzaCCShadowCameraClimate = true;
            abzaVLCloudEnds = vec2(cloudShadow(samplePos, shadowDirection), cloudShadow(samplePos - stepSize * float(VL_SAMPLES - 1), shadowDirection));
        }
    #endif

    basicWeight *= stepLength;
    absorptionBeta *= stepLength * 1.44269502;
    vec3 rayAbsorption = exp2(-absorptionBeta * (noise + VL_SAMPLES)) * basicWeight * 0.02;
    #if defined LIGHT_LEAKING_FIX && !defined END_FLASH
        rayAbsorption *= pow(clamp(eyeBrightnessSmooth.y / 240.0 + 1e-4 + float(isEyeInWater == 1), 0.0, 1.0), exp(-0.5 * stepLength));
    #endif
    if (isEyeInWater == 1) {
        rayAbsorption *= waterScattering;
    }
    vec3 stepAbsorption = exp2(absorptionBeta);
    vec3 skyScattering = abzaSkyFill(skyColorUp, sunColor, 1.0, weatherStrength) * abzaSkyFillWeather(weatherStrength) * eyeBrightnessSmooth.y / 1000.0;
    vec3 mistTint = abzaMistTint();
    stepLength *= -0.01 * 1.44269502 / max(1e-5, basicWeight);

    for (int i = 0; i < VL_SAMPLES; i++) {
        vec3 singleLight = vec3(1.0);
        #ifdef ABZA_VL_FAR_SHAFTS
            singleLight *= abzaFarShaftLight(ray, dot(samplePos - gbufferModelViewInverse[3].xyz, worldDir), samplePos);
        #endif
        vec3 sampleShadowCoord = worldPosToShadowCoord(samplePos);
        if (all(lessThan(
            abs(sampleShadowCoord - vec3(vec2(0.75), 0.5)),
            vec3(vec2(0.25), 0.5))
        )) {
            float solidShadowStrength = textureLod(shadowtex0, sampleShadowCoord, 0.0);
            singleLight *= vec3(solidShadowStrength);
            // Fully shadowed: caustics and tinted-glass shadow cannot change a zero
            if (solidShadowStrength > 0.0) {
                sampleShadowCoord.y -= 0.5;
                vec3 caustic = waterCaustic(sampleShadowCoord, samplePos, shadowDirection);
                singleLight *= caustic;
                #ifdef TRANSPARENT_SHADOW
                    sampleShadowCoord.xy += vec2(-0.5, 0.5);
                    float transparentShadowStrength = textureLod(shadowtex0, sampleShadowCoord, 0.0);
                    if (transparentShadowStrength < 1.0) {
                        vec3 transparentShadowColor = pow2(textureLod(shadowcolor0, sampleShadowCoord.st, 0.0).rgb);
                        singleLight *= mix(transparentShadowColor, vec3(1.0), vec3(transparentShadowStrength));
                    }
                #endif
            }
        }
        #ifdef SHADOW_AND_SKY
            #ifdef CLOUD_SHADOW
                if (dot(singleLight, vec3(1.0)) > 0.0) {
                    #ifdef ABZA_COMPANION_CLOUDS
                        singleLight *= abzaVLCompanion ? mix(abzaVLCloudEnds.x, abzaVLCloudEnds.y, float(i) / float(VL_SAMPLES - 1))
                                                       : abzaCloudShadowOwn(samplePos, shadowDirection);
                    #else
                    singleLight *= cloudShadow(samplePos, shadowDirection);
                    #endif
                }
            #endif
            singleLight *= sunColor * (1.0 - (1.0 - exp2(-RF_DENSITY * 4.0)) * weatherStrength) * SUNLIGHT_BRIGHTNESS;
        #else
            singleLight *= SUNLIGHT_BRIGHTNESS * endFlashIntensity * vec3(0.5, 0.2, 0.8);
        #endif
        #if defined VOLUMETRIC_FOG && defined SHADOW_AND_SKY
            float sampleVolumetricFogDensity = abzaVolumetricFogDensity(samplePos) * volumetricFogScattering;
            singleLight *= sampleVolumetricFogDensity * 5.0 * mistTint + airScattering;
            singleLight += sampleVolumetricFogDensity * skyScattering * mistTint;
        #else
            singleLight *= airScattering;
        #endif
        #ifdef SHADOW_AND_SKY
            #ifdef VOLUMETRIC_FOG
                float volumetricFogAbsorption = exp2(stepLength * sampleVolumetricFogDensity);
                result *= volumetricFogAbsorption;
            #endif
        #endif
        rayAbsorption *= stepAbsorption;
        result.rgb += singleLight * rayAbsorption;
        abzaVLFrom(singleLight * rayAbsorption, dot(samplePos - gbufferModelViewInverse[3].xyz, worldDir));
        samplePos -= stepSize;
    }
    return result;
}
#endif

#if defined ABZA_WORLD_FOG && defined ABZA_HALF_RES_CLOUDS && (defined ABZA_VL_PASS || !defined ABZA_HALF_RES_VL || !defined VOLUMETRIC_LIGHT)
    // abza/sky/HalfClouds.glsl's buffers
    uniform sampler2D colortex8;
    uniform sampler2D colortex9;

    // The clouds on the ray of one of their texels: their mean and first-hit distances and cover (a texel not computed has a
    // weight of 0 in its tag)
    vec3 abzaCloudTexel(ivec2 halfTexel) {
        vec4 info = texelFetch(colortex9, halfTexel, 0);
        return info.r > 0.0 && fract(info.a) > 0.0 ? vec3(info.rg, clamp(texelFetch(colortex8, halfTexel, 0).a, 0.0, 1.0)) : vec3(-1.0, -1.0, 0.0);
    }
#endif

#ifndef ABZA_VL_PASS
    // The half-resolution result for this pixel: bilinear over the texels whose march length matches this pixel's.
    // False where none matches (edges of nearer objects), so the caller marches at full resolution.
    bool abzaHalfResVL(float marchLength, out vec4 light) {
        light = vec4(0.0, 0.0, 0.0, 1.0);
        vec2 halfPos = (gl_FragCoord.xy - 0.5) * 0.5;
        ivec2 corner = ivec2(floor(halfPos));
        vec2 blend = halfPos - vec2(corner);
        ivec2 lastTexel = ivec2(screenSize * 0.5) - 1;
        float tag = abzaVLFrameTag(frameCounter);
        vec4 sum = vec4(0.0);
        float totalWeight = 0.0;
        for (int i = 0; i < 4; i++) {
            ivec2 offset = ivec2(i & 1, i >> 1);
            ivec2 texel = clamp(corner + offset, ivec2(0), lastTexel);
            vec4 info = abzaVLInfoFetch(texel, true);
            float weight = (abzaCornerWeight(blend, offset) + 1e-3) * float(abs(info.g - tag) < 0.5) * abzaVLLengthMatch(info.r, marchLength);
            sum += abzaVLFetch(texel, true) * weight;
            totalWeight += weight;
        }
        if (totalWeight < 1e-4) {
            return false;
        }
        light = sum / totalWeight;
        return true;
    }

    #if defined ABZA_WORLD_FOG && !(defined ABZA_HALF_RES_VL && defined VOLUMETRIC_LIGHT)
        // The clouds on this pixel's ray: their mean and first-hit distances and cover
        vec3 abzaRayCloud() {
            #ifdef ABZA_HALF_RES_CLOUDS
                return abzaCloudTexel(min(ivec2(gl_FragCoord.xy * 0.5), ivec2(screenSize * 0.5) - 1));
            #else
                return vec3(-1.0, -1.0, 0.0);
            #endif
        }
    #elif defined ABZA_WORLD_FOG
        // The clouds on this pixel's ray (their mean and first-hit distances and cover) as the half-resolution pass found
        // them, whatever surface its texels end on
        vec3 abzaRayCloud() {
            vec2 halfPos = (gl_FragCoord.xy - 0.5) * 0.5;
            ivec2 corner = ivec2(floor(halfPos));
            vec2 blend = halfPos - vec2(corner);
            ivec2 lastTexel = ivec2(screenSize * 0.5) - 1;
            float tag = abzaVLFrameTag(frameCounter);
            float depths = 0.0;
            float cover = 0.0;
            for (int i = 0; i < 4; i++) {
                ivec2 offset = ivec2(i & 1, i >> 1);
                vec4 info = abzaVLInfoFetch(clamp(corner + offset, ivec2(0), lastTexel), true);
                float weight = abzaCornerWeight(blend, offset) * info.a * float(abs(info.g - tag) < 0.5);
                depths += info.b * weight;
                cover += weight;
            }
            float mean = cover > 1e-3 ? depths / cover : -1.0;
            return cover > 1e-3 ? vec3(mean, mean, cover) : vec3(-1.0, -1.0, 0.0);
        }
    #endif
#endif
