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
//  DoF stage 2: CoC spread; TAA stage 1: velocity and blend weight
//

#extension GL_ARB_gpu_shader5 : enable

#include "/abza/debug/NanDebug.glsl"

layout(location = 0) out vec4 texBuffer3;
layout(location = 1) out vec4 texBuffer4;
layout(location = 2) out vec4 texBuffer5;

in float smoothCenterDepth;
in vec2 texcoord;

// Depth of field
    // #define DEPTH_OF_FIELD
    #define FOCUS_MODE 0 // [0 1]
    // #define HAND_DOF
    #define COC_SPREAD_SAMPLES 10 // [2 3 4 5 6 7 8 9 10 12 14 16 18 20 22 25 30 35 40 45 50 60 70 80 90 100]
    #define FOCAL_LENGTH 0.01 // [0.001 0.002 0.003 0.004 0.005 0.006 0.007 0.008 0.009 0.01 0.015 0.02 0.025 0.03 0.035 0.04 0.045 0.05 0.06 0.07 0.08 0.09 0.1 0.15 0.2 0.25 0.3 0.35 0.4 0.45 0.5 0.6 0.7 0.8 0.9 1.0]
    #define MANUAL_FOCUS_DEPTH 100.0 // [0.1 0.2 0.3 0.4 0.5 0.6 0.8 1.0 1.2 1.4 1.6 1.8 2.0 2.3 2.6 2.9 3.2 3.5 4.0 4.5 5.0 5.5 6.0 6.5 7.0 7.5 8.0 8.5 9.0 9.5 10.0 11.0 12.0 13.0 14.0 15.0 16.0 18.0 20.0 22.0 24.0 27.0 30.0 35.0 40.0 45.0 50.0 55.0 60.0 65.0 70.0 80.0 90.0 100.0 110.0 120.0 130.0 140.0 160.0 180.0 200.0 250.0 300.0 400.0 500.0]
    #define APERTURE_DIAMETER_SCALE 0.26 // [0.01 0.02 0.03 0.04 0.06 0.08 0.1 0.12 0.14 0.16 0.18 0.2 0.22 0.24 0.26 0.28 0.3 0.35 0.4 0.45 0.5 0.6 0.7 0.8 0.9 1.0 1.1 1.2 1.3 1.4 1.5 1.6 1.7 1.8 1.9 2.0 2.2 2.4 2.6 2.8 3.0 3.2 3.4 3.6 3.8 4.0 4.2 4.4 4.6 4.8 5.0 5.5 6.0 6.5 7.0 7.5 8.0 9.5 10.0 11.0 12.0 13.0 14.0 15.0 16.0 17.0 18.0 19.0 20.0 22.0 24.0 26.0 28.0 30.0 32.0 34.0 36.0 38.0 40.0 42.0 44.0 46.0 48.0 50.0 55.0 60.0 65.0 70.0 75.0 80.0 85.0 90.0 95.0 100.0]

// TAA
    #define TAA_HISTORY_WEIGHT 0.95 // [0.5 0.6 0.65 0.7 0.75 0.8 0.82 0.84 0.86 0.88 0.9 0.91 0.92 0.93 0.94 0.95 0.96 0.97 0.98 0.99]

#include "/settings/GlobalSettings.glsl"
#include "/libs/Uniform.glsl"
#include "/libs/Common.glsl"
#include "/libs/GbufferData.glsl"
#include "/abza/temporal/Temporal.glsl"
#include "/abza/temporal/History.glsl"
#include "/abza/temporal/KeptTexels.glsl"

#if TAA_STYLE == 2
    layout(location = 3) out vec4 texBuffer13;
#else
    layout(location = 3) out float texBuffer13;
#endif

float getFarthestPrevDepth(vec2 coord, out float nearest) {
    float farthest = 0.0;
    // Away from the brightness averages and the corner's focus depth (abza/temporal/KeptTexels.glsl)
    if (coord.x < 3.0 * texelSize.x) {
        coord.y = max(coord.y, 2.0 * texelSize.y);
    }
    if (coord.x > 1.0 - 3.0 * texelSize.x) {
        coord.y = min(coord.y, 1.0 - 2.0 * texelSize.y);
    }

    vec4 samples = textureGather(colortex7, coord - vec2(0.5) * texelSize, 3);
    farthest = max(max(samples.x, samples.y), max(samples.z, samples.w));
    nearest = min(min(samples.x, samples.y), min(samples.z, samples.w));

    samples = textureGather(colortex7, coord + vec2(0.5) * texelSize, 3);
    farthest = max(max(samples.x, samples.y), max(samples.z, farthest));
    nearest = min(min(samples.x, samples.y), min(samples.z, nearest));

    ivec2 texel = ivec2(coord * screenSize);
    samples.xy = vec2(texelFetch(colortex7, texel + ivec2( 1, -1), 0).w, texelFetch(colortex7, texel + ivec2(-1,  1), 0).w);
    farthest = max(farthest, max(samples.x, samples.y));
    nearest = min(nearest, min(samples.x, samples.y));

    return farthest;
}

#ifdef LOD
    vec4 depthGatherLod(vec2 coord) {
        #ifdef VOXY
            #if SR_ENABLE
                coord *= upscaleRatio;
            #endif
            return textureGather(vxDepthTexTrans, coord, 0);
        #elif defined ABZA_FAR_TERRAIN
            return abzaFarGatherNearest(coord);
        #else
            return textureGather(depthtex0, coord, 0);
        #endif
    }
#endif

float getClosestDepth(vec2 coord) {
    float closest = 2.0;

    vec4 samples = textureGather(depthtex0, coord - vec2(0.5) * texelSize, 0);
    #ifdef LOD
        samples += step(1.0, samples) * depthGatherLod(coord - vec2(0.5) * texelSize);
    #endif
    closest = min(min(samples.x, samples.y), min(samples.z, samples.w));

    samples = textureGather(depthtex0, coord + vec2(0.5) * texelSize, 0);
    #ifdef LOD
        samples += step(1.0, samples) * depthGatherLod(coord + vec2(0.5) * texelSize);
    #endif
    closest = min(min(samples.x, samples.y), min(samples.z, closest));

    samples.xy = vec2(
        textureLod(depthtex0, coord + vec2( texelSize.x, -texelSize.y), 0.0).r,
        textureLod(depthtex0, coord + vec2(-texelSize.x,  texelSize.y), 0.0).r
    );
    #ifdef LOD
        samples.xy += step(vec2(1.0), samples.xy) * vec2(
            getLodDepthWater(coord + vec2( texelSize.x, -texelSize.y)),
            getLodDepthWater(coord + vec2(-texelSize.x,  texelSize.y))
        );
    #endif

    closest = min(closest, min(samples.x, samples.y));

    return closest;
}

vec3 calculateVelocity(vec3 coord, ivec2 texel, float materialID, float parallaxOffset, vec3 movement) {
    vec3 view = coord;
    vec3 geoNormal = decodeNormal(texelFetch(colortex2, texel, 0).xy);
    float handDepth = view.z / MC_HAND_DEPTH - 0.5 / MC_HAND_DEPTH + 0.5;
    if (materialID == MAT_HAND && abs(handDepth - 0.5) < 0.5) {
        view.z = handDepth;
        view = view * 2.0 - 1.0;
        view = projectionToViewPos(view);
        #ifndef TEMPORAL_IGNORE_HAND_ANIMATION
            view += view * parallaxOffset / max(dot(geoNormal, -view), 1e-5);
            view -= gbufferModelView[3].xyz;
            vec2 handSway = abzaKeptPair(ABZA_KEPT_LENS_SWAY);
            mat3 xRotation = rotation(vec4(0.0, sin(handSway.x * 0.5), 0.0, cos(handSway.x * 0.5)));
            mat3 yRotation = rotation(vec4(sin(handSway.y * 0.5), 0.0, 0.0, cos(handSway.y * 0.5)));
            view = xRotation * yRotation * view;
            view += gbufferPreviousModelView[3].xyz;
            view -= view * parallaxOffset / max(dot(geoNormal, -view), 1e-5);
        #endif
        view = viewToProjectionPos(view);
        view.z *= MC_HAND_DEPTH;
        view = view * 0.5 + 0.5;
    }
    else if (coord.z > 0.7) {
        #ifdef LOD
            if (coord.z > 1.0) {
                view.z -= 1.0;
                view = projectionToViewPosLod(view * 2.0 - 1.0);
            } else
        #endif
        {
            view = projectionToViewPos(view * 2.0 - 1.0);
        }
        if (coord.z - float(coord.z > 1.0) < 1.0 && materialID != MAT_END_PORTAL) {
            view += view * parallaxOffset / max(dot(geoNormal, -view), 1e-5);
            view = viewToWorldPos(view);
            view += movement;
            view = prevWorldToViewPos(view);

            vec3 prevViewNormal = mat3(gbufferPreviousModelView) * mat3(gbufferModelViewInverse) * geoNormal;
            view -= view * parallaxOffset / max(dot(prevViewNormal, -view), 1e-5);
        }
        else {
            view = mat3(gbufferModelViewInverse) * view;
            view = mat3(gbufferPreviousModelView) * view;
        }
        #ifdef LOD
            if (coord.z > 1.0) {
                view = prevViewToProjectionPosLod(view);
                view.z += 2.0;
            } else
        #endif
        {
            view = prevViewToProjectionPos(view);
        }
        view = view * 0.5 + 0.5;
    }
    vec3 velocity = view - coord;
    return velocity;
}

float getDepthConfidenceFactor(vec3 coord, vec3 velocity) {
    vec2 prevCoord = coord.st + velocity.xy;
    float prevNearestDepth;
    float prevDepth = getFarthestPrevDepth(prevCoord, prevNearestDepth);
    float depthDiffFactor = step(coord.z + velocity.z, prevDepth + 1e-3);
    depthDiffFactor *= abzaHandHistoryFactor(coord.z, prevNearestDepth);
    depthDiffFactor *= abzaUncoveredFactor(coord.z, coord.z + velocity.z, prevNearestDepth);
    return depthDiffFactor;
}

float circleOfConfusionRadius(float sampleDepth, float focusDepth) {
    float circleRadius = 1.0;
    if (sampleDepth < 0.0) {
        #ifdef HAND_DOF
            sampleDepth = min(focusDepth, sampleDepth);
        #else
            circleRadius = 0.0;
        #endif
    }
    circleRadius *= (abs(sampleDepth) - focusDepth) / (abs(sampleDepth) * (focusDepth - FOCAL_LENGTH)) * APERTURE_DIAMETER_SCALE / MAX_BLUR_RADIUS;
    return circleRadius;
}

void main() {
    // A lens focuses no nearer than its focal length
    #if FOCUS_MODE == 0
        const float minFocalLength = max(FOCAL_LENGTH + 0.01, 0.3);
        float focusDepth = max(minFocalLength, screenToViewDepth(smoothCenterDepth));
    #elif FOCUS_MODE == 1
        float focusDepth = max(FOCAL_LENGTH + 0.01, MANUAL_FOCUS_DEPTH);
    #endif

    ivec2 texel = ivec2(gl_FragCoord.st);
    vec4 centerData = texelFetch(colortex3, texel, 0);
    centerData.rgb = max(centerData.rgb, vec3(0.0));
    float centerDepth = uintBitsToFloat(textureLod(colortex6, texcoord, 0.0).x);
    if (abzaKeptTexel(texel, ABZA_KEPT_LENS_TEXELS)) {
        centerDepth = focusDepth;
    }
    float centerCoC = circleOfConfusionRadius(centerDepth, focusDepth);
    float sampleRadius = clamp(abs(centerCoC), 0.0, 1.0);

    #ifdef DEPTH_OF_FIELD
        float strength = 15.0 * MAX_BLUR_RADIUS;
        #if SR_ENABLE
            strength *= SR_RENDER_SCALE_FACTOR;
        #endif
        vec2 noise = blueNoiseTemporal(texcoord).xy;
        float radius2 = noise.y / COC_SPREAD_SAMPLES;
        float noiseAngle = noise.x * PI * 2.0;
        float cosNoise = cos(noiseAngle);
        float sinNoise = sin(noiseAngle);
        vec2 angle = vec2(cosNoise, sinNoise) * strength;

        for (int i = 0; i < COC_SPREAD_SAMPLES; i++) {
            float radius = sqrt(radius2);
            vec2 sampleCoord = texcoord + texelSize * radius * angle;
            float sampleDepth = uintBitsToFloat(textureLod(colortex6, sampleCoord, 0.0).x);
            angle = goldenRotate * angle;
            radius2 += 1.0 / COC_SPREAD_SAMPLES;
            float sampleCoC = clamp(abs(circleOfConfusionRadius(sampleDepth, focusDepth)), 0.0, 1.0);
            if (sampleCoC > radius && abs(sampleDepth) <= abs(centerDepth)) {
                sampleRadius = max(sampleRadius, sampleCoC);
                if (abs(centerCoC) < sampleCoC - radius) {
                    centerCoC = radius - sampleCoC;
                }
            }
        }
    #else
        centerData.rgb = clamp(pow(0.005 * centerData.rgb, vec3(1.0 / 2.2)), vec3(0.0), vec3(1.0)) * 10.0;
    #endif

    texBuffer4 = vec4(texelFetch(colortex7, texel, 0).rgb, max(1e-5, sampleRadius));
    texBuffer3 = vec4(centerData.rgb, centerCoC);

    float closestDepth = getClosestDepth(texcoord);
    vec3 closest = vec3(texcoord, closestDepth);

    float materialID = 2.0 * clamp(centerDepth * -1e+10, 0.0, 1.0) + 4.0 * clamp(-centerData.w, 0.0, 1.0);
    vec3 velocity = calculateVelocity(closest, texel, materialID, abs(centerData.w) * PARALLAX_DEPTH * 0.2, cameraMovement);
    velocity = velocity * clamp(inversesqrt(dot(velocity.st, velocity.st)), 0.0, 1.0);
    // After a jump (a teleport) nothing on screen comes from the last frame, and nothing is blurred
    bool jumped = abzaHistoryJumped();
    velocity *= float(!jumped);

    float blendWeight = float(!jumped);
    float historyFrames = 0.0;
    // colortex5's z: the surface's distance factor in style 1, 1.0 and how far a thin light is held in style 2
    float clipFactor = 1.0;
    vec2 thinLight = vec2(0.0);
    #ifdef TAA
        float depthDiffFactor = getDepthConfidenceFactor(closest, velocity);
        if (depthDiffFactor < 0.5 && !jumped) {
            // Surfaces carried along with the camera, such as a vehicle being ridden
            vec3 carriedVelocity = calculateVelocity(closest, texel, materialID, abs(centerData.w) * PARALLAX_DEPTH * 0.2, vec3(0.0));
            carriedVelocity = carriedVelocity * clamp(inversesqrt(dot(carriedVelocity.st, carriedVelocity.st)), 0.0, 1.0);
            depthDiffFactor = getDepthConfidenceFactor(closest, carriedVelocity);
            if (depthDiffFactor > 0.5) {
                velocity = carriedVelocity;
            }
        }

        #if TAA_STYLE == 0
            blendWeight *= abzaTaaMotionWeight(velocity.xy, closest.z);
        #elif TAA_STYLE == 2
            blendWeight *= abzaTaaMotionWeight(abzaShowsEntity(texel) ? velocity.xy : abzaMovementBeyondTurn(texcoord, velocity.xy), closest.z);
        #endif
        blendWeight *= float(all(lessThan(floatBitsToUint(closest.st + velocity.st), floatBitsToUint(screenEdge))));
        blendWeight *= depthDiffFactor;
        #if TAA_STYLE == 1
            clipFactor = abzaTaaDistanceFactor(closest);
        #endif
        float thinHold = 0.0;
        #ifdef ABZA_THIN_LIGHTS
            bool thinSeen = false;
            if (!jumped) {
                thinLight = abzaThinLight(texcoord, texel, closest.st + velocity.st, texelFetch(depthtex0, texel, 0).r, velocity.st, blendWeight, thinHold, thinSeen);
            }
        #endif
        blendWeight = abzaTaaHistoryWeight(closest.st + velocity.st, blendWeight, clipFactor, thinHold, historyFrames);
        #ifdef ABZA_THIN_LIGHTS
            historyFrames = abzaThinLightHistory(historyFrames, thinHold, thinSeen);
            clipFactor += thinHold;
        #endif
        #if SR_ENABLE
            blendWeight = 0.0;
        #endif
    #endif

    #if SR_ENABLE
        velocity.st *= upscaleRatio;
    #endif
    texBuffer5 = vec4(velocity.st, clipFactor, blendWeight);
    #if TAA_STYLE == 2
        texBuffer13 = vec4(historyFrames, thinLight, 0.0);
    #else
        texBuffer13 = historyFrames;
    #endif
}

/* RENDERTARGETS: 3,4,5,13 */

#define ABZA_NAN_PASS 19
#define ABZA_NAN_OUTPUTS abzaNanBad(texBuffer3) || abzaNanBad(texBuffer4) || abzaNanBad(texBuffer5) || abzaNanBad(texBuffer13)
#include "/abza/debug/NanDebugMain.glsl"
