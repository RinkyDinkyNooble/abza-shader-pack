//     _________      __        __     ___       __     __________      ________        ______        __           
//    /  _____  \    |  |      |  |   |   \     |  |   |   _____  \    |__    __|      /  __  \      |  |          
//   /  /     \__\   |  |      |  |   |    \    |  |   |  |     \  \      |  |        /  /  \  \     |  |          
//  |  |             |  |      |  |   |  |  \   |  |   |  |      |  |     |  |       /  /    \  \    |  |          
//   \  \______      |  |      |  |   |  |\  \  |  |   |  |      |  |     |  |      |  |______|  |   |  |          
//    \______  \     |  |      |  |   |  | \  \ |  |   |  |      |  |     |  |      |   ______   |   |  |          
//           \  \    |  |      |  |   |  |  \  \|  |   |  |      |  |     |  |      |  |      |  |   |  |          
//  ___       |  |   |  |      |  |   |  |   \  |  |   |  |      |  |     |  |      |  |      |  |   |  |          
//  \  \_____/  /     \  \____/  /    |  |    \    |   |  |_____/  /    __|  |__    |  |      |  |   |  |_________ 
//   \_________/       \________/     |__|     \___|   |__________/    |________|   |__|      |__|   |____________|
//
//  General Public License v3.0. Copyright (C) 2026 GeForceLegend.
//  https://github.com/GeForceLegend/Sundial-Lite
//  https://www.gnu.org/licenses/gpl-3.0.en.html
//
//  Lighting that need to be calculated in visibility bitmask; Write current solid depth for GI accumulation
//

#extension GL_ARB_gpu_shader5 : enable

#include "/abza/debug/NanDebug.glsl"

#ifndef ABZA_MIRROR_LIGHT_PASS
layout(location = 0) out vec4 texBuffer3;
layout(location = 1) out uint texBuffer6;
#endif

in vec2 texcoord;

uniform vec3 viewShadowDirection;

#define PCSS
#define PCSS_SAMPLES 9 // [2 3 4 5 6 7 8 9 10 12 14 16 18 20 25 30 36]
#define SCREEN_SPACE_SHADOW_SAMPLES 12 // [2 3 4 5 6 7 8 9 10 12 14 16 18 20 25 30 35 40 45 50]
#define SCREEN_SPACE_SHADOW

const float shadowDistance = 80.0; // [16.0 32.0 48.0 64.0 80.0 120.0 160.0 200.0 240.0 280.0 320.0 360.0 400.0 480.0 560.0 640.0]

#include "/settings/CloudSettings.glsl"
#include "/settings/GlobalSettings.glsl"
#include "/libs/Uniform.glsl"
#include "/libs/Common.glsl"
#include "/libs/Atmosphere.glsl"
#include "/libs/Cloud.glsl"
#include "/libs/GbufferData.glsl"
#include "/libs/Shadow.glsl"
#ifdef ABZA_FAR_TERRAIN
    #include "/abza/far/FarShadow.glsl"
#endif
#include "/abza/sky/Sky.glsl"
#include "/abza/lighting/Sheen.glsl"
#define ABZA_LAMP_PLANT_LATTICE
#define ABZA_BEAM_SOFT_PROGRAM
#include "/abza/lighting/Lamps.glsl"
#include "/abza/lighting/PlantSway.glsl"
#ifdef ABZA_PLANT_SWAY
    uniform sampler2D colortex11;
#endif
#include "/abza/temporal/KeptTexels.glsl"

#if defined SHADOW_AND_SKY || defined END_FLASH
    #include "/abza/lighting/SunLookups.glsl"
    #include "/abza/lighting/SoftShadow.glsl"
#endif

#include "/abza/lighting/DirectLight.glsl"

#if defined ABZA_LAMPS && defined REFLECTION && !defined ABZA_MIRROR_LIGHT_PASS
    #include "/abza/reflections/ReflectionPlaces.glsl"
    // The lamps' part of the light on screen, for the rays that take it from there; free until the rays are kept (composite1_a,
    // abza/reflections/ReflectionAccumulation.glsl)
    layout(r16f) writeonly uniform image2D abzaRL;
#endif

#ifndef ABZA_MIRROR_LIGHT_PASS
void main() {
    ivec2 texel = ivec2(gl_FragCoord.st);
    GbufferData gbufferData = getGbufferData(texel, texcoord);
    vec3 viewPos;
    vec3 viewPosNoPOM;
    float depthWithParallax = uintBitsToFloat(texelFetch(colortex6, texel, 0).x);
    #ifdef LOD
        if (gbufferData.depth == 1.0) {
            gbufferData.depth = getLodDepthSolidDeferred(texcoord);
            viewPos = screenToViewPosLod(texcoord, gbufferData.depth - 1e-7);
            viewPosNoPOM = viewPos;
            gbufferData.depth = -gbufferData.depth;
        } else
    #endif
    {
        float handDepth = gbufferData.depth / MC_HAND_DEPTH - 0.5 / MC_HAND_DEPTH + 0.5;
        if (gbufferData.materialID == MAT_HAND && abs(handDepth - 0.5) < 0.5) {
            gbufferData.depth = handDepth;
        }
        float depthWithHand = gbufferData.depth - 1e-7;
        vec3 viewDirection = vec3(texcoord * 2.0 - 1.0, gbufferProjectionInverse[3].z);
        #ifdef TAA
            viewDirection.xy -= taaOffset;
        #endif
        #if SR_ENABLE
            viewDirection.xy = viewDirection.xy * upscaleRatio + upscaleRatio - 1.0;
        #endif
        viewDirection.xy = vec2(gbufferProjectionInverse[0].x, gbufferProjectionInverse[1].y) * viewDirection.xy + gbufferProjectionInverse[3].xy;
        depthWithHand = depthWithHand * 2.0 - 1.0;
        viewPosNoPOM = viewDirection / (gbufferProjectionInverse[2].w * depthWithHand + gbufferProjectionInverse[3].w);
        depthWithHand = depthWithParallax - float(depthWithParallax > 1.0);
        viewPos = viewDirection / (gbufferProjectionInverse[2].w * (depthWithHand * 2.0 - 1.0) + gbufferProjectionInverse[3].w);
    }
    float blendedFrames = gbufferData.albedo.w * 255.0;
    // No ambient occlusion history on the selection outline (the depth's lowest bit, Deferred0)
    texBuffer6 = packF8D24(blendedFrames * float((floatBitsToUint(depthWithParallax) & 1u) == 0u), gbufferData.depth);
    if (abzaKeptTexel(texel, ABZA_KEPT_HAND_TEXELS)) {
        texBuffer6 = floatBitsToUint(depthWithParallax);
    }
    vec3 worldPos = mat3(gbufferModelViewInverse) * viewPosNoPOM;

    vec4 finalColor = vec4(vec3(0.0), blendedFrames);
    vec3 lampLight = vec3(0.0);
    if (abs(gbufferData.depth) < 1.0) {
        worldPos += gbufferModelViewInverse[3].xyz;
        vec3 worldGeoNormal = normalize(mat3(gbufferModelViewInverse) * gbufferData.geoNormal);

        finalColor.rgb += gbufferData.emissive * PBR_BRIGHTNESS * PI;
        finalColor.rgb *= gbufferData.albedo.rgb;

        vec2 noise = blueNoiseTemporal(texcoord).xy;
        #ifdef ABZA_SHADOWS
            float viewLength = inversesqrt(dot(viewPos, viewPos));
            float visibility = 1.0;
            #ifdef SCREEN_SPACE_SHADOW
                visibility = screenSpaceShadow(viewPos, dot(worldGeoNormal, shadowDirection), viewLength, gbufferData.porosity, noise, float(depthWithParallax > 1.0));
            #endif
            bool underClouds = true;
            #ifdef ABZA_FAR_NO_CLOUD_SHADOW
                underClouds = gbufferData.depth >= 0.0;
            #endif
            AbzaLitSurface surface = AbzaLitSurface(
                abzaMaterial(gbufferData.smoothness, gbufferData.metalness, gbufferData.albedo.rgb), gbufferData.albedo.rgb, gbufferData.porosity,
                gbufferData.lightmap.y, gbufferData.materialID, worldPos, worldGeoNormal, 1.0 / viewLength, viewPos * viewLength, gbufferData.normal
            );
            finalColor.rgb += abzaDirectLight(surface, viewShadowDirection, visibility, underClouds, true, noise);
        #endif
        #ifdef ABZA_LAMPS
            if (abzaLampCount() > 0) {
                // The lamps' shadow maps show plants as they stand without wind
                vec3 stillPos = worldPos;
                bool groundPlant = false;
                #ifdef ABZA_PLANT_SWAY
                    if (gbufferData.materialID != MAT_HAND) {
                        vec4 swayData = texelFetch(colortex11, texel, 0);
                        stillPos -= abzaSwayOf(swayData, worldGeoNormal);
                        #ifdef ABZA_LAMPS_GROUND
                            // (particles and the selection outline leave colortex11 as it was)
                            groundPlant = (gbufferData.materialID == MAT_GRASS || gbufferData.materialID == MAT_DEFAULT) && abzaSwayGround(swayData);
                        #endif
                    }
                #endif
                #ifdef ABZA_LAMPS_SUN
                    abzaBeamOnScreen(viewPos, float(depthWithParallax > 1.0));
                #endif
                lampLight = abzaLampLight(
                    abzaMaterial(gbufferData.smoothness, gbufferData.metalness, gbufferData.albedo.rgb), gbufferData.albedo.rgb, worldPos, stillPos, worldGeoNormal,
                    normalize(mat3(gbufferModelViewInverse) * gbufferData.normal), normalize(mat3(gbufferModelViewInverse) * viewPos),
                    gbufferData.materialID, gbufferData.porosity, groundPlant, true, noise
                );
                finalColor.rgb += lampLight;
            }
        #endif
    }
    else {
        #ifdef SHADOW_AND_SKY
            vec3 worldDir = normalize(worldPos);
            #ifdef ABZA_WORLD
                finalColor.rgb = gbufferData.albedo.rgb * (2.0 + 2.0 * abzaDayStars(texel) + STAR_TEXTURE_BRIGHTNESS * abzaStarMask(worldDir, gbufferData.albedo.rgb));
            #else
                finalColor.rgb = renderSun(worldDir, sunDirection, vec3(300.0)) + gbufferData.albedo.rgb * 2.0;
            #endif
        #endif
    }

    #if defined ABZA_LAMPS && defined REFLECTION
        if (abzaLampCount() > 0) {
            imageStore(abzaRL, abzaRAWritten(texel), vec4(dot(lampLight, vec3(1.0 / 3.0))));
        }
    #endif

    texBuffer3 = finalColor;
}

/* DRAWBUFFERS:36 */

#define ABZA_NAN_PASS 4
#define ABZA_NAN_OUTPUTS abzaNanBad(texBuffer3)
#include "/abza/debug/NanDebugMain.glsl"
#endif
