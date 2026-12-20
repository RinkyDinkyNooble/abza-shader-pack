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
//  Visibility bitmask things; Lighting that don't need to be calculated in visibility bitmask
//

#include "/abza/debug/NanDebug.glsl"

layout(location = 0) out vec4 texBuffer3;
layout(location = 1) out vec4 texBuffer5;
layout(location = 2) out vec4 texBuffer10;

in vec2 texcoord;

#ifdef SHADOW_AND_SKY
    in vec3 skyColorUp;
#else
    const vec3 skyColorUp = vec3(0.0);
#endif

#define VB_TRACE_COUNT 1 // [1 2 3 4 5 6 7 8 10 12 16 20 24 32]
#define VB_STEPS 16 // [4 6 8 12 16 20 24 32 40 48 64 80 96 112 128]
#define VB_GI_LENGTH 514.0 // [64.0 80.0 96.0 114.0 128.0 160.0 192.0 224.0 256.0 320.0 384.0 448.0 514.0 640.0 768.0 896.0 1024.0 1280.0 1536.0 1792.0 2048.0]
#define VB_AO_LENGTH 128.0 // [64.0 80.0 96.0 114.0 128.0 160.0 192.0 224.0 256.0 320.0 384.0 448.0 514.0 640.0 768.0 896.0 1024.0 1280.0 1536.0 1792.0 2048.0]

#include "/settings/CloudSettings.glsl"
#include "/settings/GlobalSettings.glsl"
#include "/libs/Uniform.glsl"
#include "/libs/Common.glsl"
#include "/libs/GbufferData.glsl"
#include "/abza/lighting/GI.glsl"
#include "/abza/lighting/AO.glsl"
#include "/abza/lighting/Ambient.glsl"
#include "/abza/lighting/NightLight.glsl"
#include "/abza/lighting/Material.glsl"
#include "/abza/lighting/HeldLight.glsl"
#ifdef ABZA_LATTICE_AO
    #include "/abza/lattice/Lattice.glsl"
#endif

#include "/abza/lighting/AOTrace.glsl"
#include "/abza/lighting/EntityShade.glsl"

// What the trace finds around a surface: the light that bounces onto it (rgb) and the share of the sky hidden from it (a); the
// share hidden close by, its creases; the light mobs and vehicles take (EntityShade.glsl)
struct AbzaTraced {
    vec4 light;
    float crease;
    float entityShade;
};

AbzaTraced screenSpaceVisibiliyBitmask(vec3 originViewPos, vec3 normal, vec2 texcoord, float isOriginNotHand) {
    vec3 viewDir = -normalize(originViewPos);
    vec4 Q_toV = GetQuaternion(viewDir);
    vec4 Q_fromV = Q_toV * vec4(vec3(-1.0), 1.0);
    vec3 normalVVS = Transform_Qz0(normal, Q_fromV);

    vec2 noise = texelFetch(noisetex, ivec2(screenSize * texcoord) & 63, 0).xy + vec2(0.734375, 0.359375) * float(frameCounter & 63);
    vec4 originProjPos = vec4(vec3(gbufferProjection[0].x, gbufferProjection[1].y, gbufferProjection[2].z) * originViewPos + gbufferProjection[3].xyz, -originViewPos.z);
    #ifdef TAA
        originProjPos.xy += taaOffset * originProjPos.w;
    #endif
    float originProjScale = 0.5 / originProjPos.w;
    vec2 originCoord = vec2(originProjPos.xy * originProjScale + 0.5);
    #if SR_ENABLE
        originCoord *= renderScale;
    #endif

    vec4 totalSamples = vec4(0.0);
    float creaseSum = 0.0;
    for (int i = 0; i < ABZA_VB_TRACES; i++) {
        const float r2Double = 0.7548776662;
        noise = fract(noise + vec2(r2Double, r2Double * r2Double));
        vec2 screenDir = SamplePartialSliceDir(normalVVS, noise.x);
        vec3 rayDir = Transform_Vz0Qz0(screenDir, Q_toV);

        vec4 projDirection = vec4(vec3(gbufferProjection[0].x, gbufferProjection[1].y, gbufferProjection[2].z) * rayDir, -rayDir.z);
        projDirection.xy += gbufferProjection[2].xy * rayDir.z;
        float traceLength = projIntersectionScreenEdge(originProjPos, projDirection);

        vec4 targetProjPos = originProjPos + projDirection * traceLength;
        float targetProjScale = 0.5 / targetProjPos.w;
        vec2 targetCoord = vec2(targetProjPos.xy * targetProjScale + 0.5);
        #if SR_ENABLE
            targetCoord *= renderScale;
        #endif

        vec2 sampleRange = (targetCoord - originCoord) * screenSize;
        float projTraceLength = inversesqrt(dot(sampleRange, sampleRange));
        vec2 stepDir = sampleRange * projTraceLength * texelSize;
        float VB_LENGTH = VB_AO_LENGTH;
        #ifdef VBGI
            VB_LENGTH = VB_GI_LENGTH;
        #endif
        float stepScale = log2(max(1.0 / VB_LENGTH, clamp(projTraceLength, 0.0, 1.0))) / -float(VB_STEPS);

        vec3 sliceN = cross(viewDir, rayDir);
        vec3 projN = normal - sliceN * dot(normal, sliceN);
        float projNSqrLen = dot(projN, projN);
        if (projNSqrLen != 0.0) {
            vec3 T = cross(sliceN, projN);
            float projNRcpLen = inversesqrt(projNSqrLen);
            float cosN = dot(projN, viewDir) * projNRcpLen;
            float angN = signMul(ACos(cosN), dot(viewDir, T));
            float sinN = sin(angN);

            float w0 = clamp((sinN / (cosN + angN * sinN)) * (PI/4.0) + 0.5, 0.0, 1.0);
            float t1 = 0.25 / (cosN + angN * sinN);
            float t01 = (3.0 * cosN + (4.0 * angN + PI) * sinN) * t1;

            // partial slice re-mapping constants
            float w0_remap_mul = 32.0 / (1.0 - w0);
            float w0_remap_add = -w0 * w0_remap_mul + 64.0;
            w0_remap_add += w0_remap_mul * t01;
            w0_remap_mul *= t1;

            uint occBits = 0u;
            uint creaseBits = 0u;
            float stepSize = exp2(stepScale * noise.y);
            stepScale = exp2(stepScale);

            for (int j = 0; j < VB_STEPS; j++) {
                vec2 sampleCoord = originCoord + stepDir * stepSize;
                ivec2 sampleTexel = ivec2(sampleCoord * screenSize);
                uint sampleBits = texelFetch(colortex6, sampleTexel, 0).r;
                float sampleDepth = uintBitsToFloat(sampleBits);
                stepSize *= stepScale;
                vec3 sampleViewPos = vec3(sampleCoord * 2.0 - 1.0, 1.0);
                #ifdef TAA
                    sampleViewPos.xy -= taaOffset;
                #endif
                #if SR_ENABLE
                    sampleViewPos.xy = sampleViewPos.xy * upscaleRatio + upscaleRatio - 1.0;
                #endif
                sampleViewPos.xy = vec2(gbufferProjectionInverse[0].x, gbufferProjectionInverse[1].y) * sampleViewPos.xy + gbufferProjectionInverse[3].xy;

                if (any(greaterThan(floatBitsToUint(sampleCoord), floatBitsToUint(screenEdge)))) {
                    break;
                }
                if (abs(sampleDepth) != 1.0) {
                    float isHand = float(sampleDepth > 1.0);
                    // The hand for world pixels and the selection outline (the depth's lowest bit, Deferred0) occlude nothing
                    if (isHand * isOriginNotHand > 0.5 || (sampleBits & 1u) != 0u) {
                        continue;
                    }
                    #ifdef LOD
                        if (sampleDepth < 0.0) {
                            sampleViewPos.z = projInvLod()[3].z;
                            sampleViewPos /= projInvLod()[2].w * (-sampleDepth * 2.0 - 1.0) + projInvLod()[3].w;
                        }
                        else
                    #endif
                    {
                        sampleViewPos.z = gbufferProjectionInverse[3].z;
                        sampleViewPos /= gbufferProjectionInverse[2].w * ((sampleDepth - isHand) * 2.0 - 1.0) + gbufferProjectionInverse[3].w;
                    }

                    vec3 deltaPosFront = sampleViewPos - originViewPos;
                    vec3 deltaPosBack = deltaPosFront + sampleViewPos * inversesqrt(clamp(dot(sampleViewPos, sampleViewPos) * (0.1 + 0.15 * isOriginNotHand), 0.0, 1.0)) * 0.1;

                    uint occBits0 = abzaOccluderBits(deltaPosFront, deltaPosBack, viewDir, angN, sinN, w0_remap_mul, w0_remap_add);
                    uint visBits0 = occBits0 & (~occBits);
                    creaseSum += abzaCreaseSample(creaseBits, deltaPosFront, sampleViewPos, viewDir, angN, sinN, w0_remap_mul, w0_remap_add);
                    #ifdef VBGI
                        if(visBits0 != 0u) {
                            float vis0 = float(CountBits(visBits0)) * (1.0 / 32.0);
                            vec4 sampleData = abzaGISample(sampleTexel, stepSize / stepScale);
                            totalSamples.rgb += sampleData.rgb * vis0 * clamp(1.0 - isOriginNotHand * isHand, 0.0, 1.0);
                        }
                    #endif
                    occBits = occBits | occBits0;
                }
            }
            float occ0 = float(CountBits(occBits)) * (1.0 / 32.0);
            totalSamples.a += occ0;
        }
    }
    const float slices = 32.0 * float(ABZA_VB_TRACES);
    return AbzaTraced(totalSamples / ABZA_VB_TRACES, creaseSum * isOriginNotHand / slices, 0.0);
}

// How far the normal map turns a surface toward the light source in the player's hand
float abzaHeldTilt(GbufferData gbufferData, vec3 worldPos) {
    float tilt = 0.0;
    #if defined IS_IRIS && defined DIRECTIONAL_LIGHT_LEVEL
        vec3 viewOffset = worldToViewPos(worldPos + relativeEyePosition);
        tilt = (dot(viewOffset, gbufferData.geoNormal) - dot(viewOffset, gbufferData.normal)) * inversesqrt(dot(viewOffset, viewOffset));
        tilt = signMul(sqrt(abs(tilt)), tilt) * DIRECTIONAL_BLOCK_LIGHT_STRENGTH;
    #endif
    return tilt;
}

// What is hidden from a surface at viewPos and the light that bounces onto it, this frame's trace blended with the frames before:
// light, crease and entityShade are kept for the next frame, occlusion and shadeCrease shade the surface. blendWeight: this
// frame's share, all of it on the selection outline (isLine), which takes no occlusion, crease shading or bounce light and
// keeps none (Deferred11)
AbzaTraced abzaHiddenLight(GbufferData gbufferData, vec3 viewPos, float isOriginNotHand, bool isLine, float blendWeight, out float occlusion, out float shadeCrease) {
    ivec2 texel = ivec2(gl_FragCoord.st);
    #ifdef ABZA_LATTICE_AO
        // Ambient occlusion and crease shading baked into Shaders Companion's lattice where it covers the surface: no
        // noise, no history. Its window reaches at least 24 blocks from the camera; VBAO takes over from 18 to 23 blocks.
        float latticeOcclusion = 0.0;
        float latticeCrease = 0.0;
        float latticeShare = 0.0;
        if (isOriginNotHand > 0.5 && !isLine && gbufferData.depth >= 0.0) {
            vec3 latticeNormal = normalize(mat3(gbufferModelViewInverse) * gbufferData.geoNormal);
            latticeShare = abzaLatticeOcclusionAt(viewToWorldPos(viewPos), latticeNormal, true, latticeOcclusion, latticeCrease);
        }
    #endif

    AbzaTraced found = AbzaTraced(vec4(0.0), 0.0, 0.0);
    #ifdef ABZA_VB_TRACE
        bool traces = !isLine;
        #if defined ABZA_LATTICE_AO && !defined VBGI
            // Where the lattice alone answers, the visibility bitmask isn't traced
            traces = traces && latticeShare < 1.0;
        #endif
        #if !defined HAND_AMBIENT_OCCLUSION && !defined VBGI
            // The hand and held items take neither ambient occlusion nor bounce light
            traces = traces && isOriginNotHand > 0.5;
        #endif
        if (traces) {
            found = screenSpaceVisibiliyBitmask(viewPos, gbufferData.normal, texcoord, isOriginNotHand);
            #ifndef AMBIENT_OCCLUSION
                found.light.w = 0.0;
            #endif
        }
    #endif

    found.light = mix(texelFetch(colortex5, texel, 0), found.light, blendWeight);
    found.crease = abzaCrease(texel, found.crease, blendWeight);
    #ifdef ABZA_ENTITY_SHADE
        if (latticeShare > 0.0) {
            found.entityShade = abzaEntityShadeSmooth(texel, viewPos, gbufferData.geoNormal, gbufferData.parallaxOffset, 1.0 / blendWeight);
            abzaAddEntityShade(found.entityShade, latticeOcclusion, latticeCrease);
        }
    #endif

    occlusion = found.light.w * (1.0 - 0.15 * blendWeight);
    shadeCrease = found.crease;
    #ifdef ABZA_LATTICE_AO
        occlusion = mix(occlusion, latticeOcclusion, latticeShare);
        shadeCrease = mix(shadeCrease, latticeCrease, latticeShare);
        if (latticeShare >= 1.0) {
            // Kept as the history VBAO starts from if the surface leaves the field
            found.light.w = latticeOcclusion;
            found.crease = latticeCrease;
        }
    #endif
    #ifndef HAND_AMBIENT_OCCLUSION
        // No ambient occlusion on the hand and held items; their bounce light stays
        occlusion *= isOriginNotHand;
        shadeCrease *= isOriginNotHand;
    #endif
    return found;
}

void main() {
    ivec2 texel = ivec2(gl_FragCoord.st);
    GbufferData gbufferData = getGbufferData(texel, texcoord);
    vec3 viewPos;
    float isOriginNotHand = 1.0;
    uint depthBits = texelFetch(colortex6, texel, 0).r;
    gbufferData.depth = uintBitsToFloat(depthBits);
    bool isLine = (depthBits & 1u) != 0u;
    #ifdef LOD
        if (gbufferData.depth < 0.0) {
            viewPos = screenToViewPosLod(texcoord, -gbufferData.depth - 1e-7);
        } else
    #endif
    {
        float isHand = float(gbufferData.depth > 1.0);
        isOriginNotHand -= isHand;
        gbufferData.depth -= isHand;
        viewPos = screenToViewPos(texcoord, gbufferData.depth - 1e-7);
    }
    AbzaTraced kept = AbzaTraced(vec4(0.0), 0.0, 0.0);
    // rgb: Deferred11's light; a: the frames the surface's history holds
    vec4 colorData = texelFetch(colortex3, texel, 0);
    vec3 color = colorData.rgb;
    if (abs(gbufferData.depth) < 1.0) {
        float NdotV = clamp(dot(viewPos, -gbufferData.normal) * inversesqrt(dot(viewPos, viewPos)), 0.0, 1.0);
        vec3 worldPos = viewToWorldPos(viewPos);
        float occlusion;
        float crease;
        float blendWeight = isLine ? 1.0 : clamp(1.0 / colorData.w, 0.0, 1.0);
        kept = abzaHiddenLight(gbufferData, viewPos + gbufferData.geoNormal * 3e-3, isOriginNotHand, isLine, blendWeight, occlusion, crease);
        color = abzaCreaseDirect(color, gbufferData.albedo.rgb, gbufferData.emissive, crease);

        vec3 worldNormal = mat3(gbufferModelViewInverse) * gbufferData.normal;
        vec2 sides = vec2(1.0);
        #ifdef ABZA_HELD_LIGHT
            if (gbufferData.materialID == MAT_HAND) {
                sides = abzaHeldSides(worldNormal, gbufferData.lightmap.x, gbufferData.lightmap.y, worldPos);
            }
        #endif
        vec3 lightColor = abzaAmbientLight(
            gbufferData.lightmap.x, gbufferData.lightmap.y, worldPos, worldNormal, gbufferData.materialID == MAT_GRASS,
            abzaNightLight(), abzaHeldTilt(gbufferData, worldPos), sides
        );
        lightColor *= 1.0 - occlusion;
        #ifdef VBGI
            lightColor += kept.light.rgb;
        #endif
        lightColor *= abzaCreaseLight(crease, 1.0);
        lightColor *= abzaAmbientWeight(abzaMaterial(gbufferData.smoothness, gbufferData.metalness, gbufferData.albedo.rgb), NdotV);
        color += lightColor * gbufferData.albedo.rgb;
    }
    texBuffer3 = vec4(color, 1.0);
    texBuffer5 = kept.light;
    texBuffer10 = vec4(kept.crease, kept.entityShade, 0.0, 0.0);
}

/* RENDERTARGETS: 3,5,10 */

#define ABZA_NAN_PASS 5
#define ABZA_NAN_OUTPUTS abzaNanBad(texBuffer3) || abzaNanBad(texBuffer5) || abzaNanBad(texBuffer10)
#include "/abza/debug/NanDebugMain.glsl"
