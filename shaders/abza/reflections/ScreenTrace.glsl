//
//  ABZA Shader: a reflection ray followed over the depth on screen (Composite0), by Sundial Lite's method: even steps from the
//  surface to where the ray leaves the screen, and halved ones from the first step that ends behind a surface
//

#ifndef ABZA_SCREEN_TRACE_GLSL
#define ABZA_SCREEN_TRACE_GLSL

#include "/abza/ScreenDepth.glsl"

// #define SCREEN_SPACE_REFLECTION_EDGE_FADE
#define SCREEN_SPACE_REFLECTION_STEP 16 // [2 3 4 5 6 7 8 10 12 14 16 20 24 28 32]
#define SCREEN_SPACE_REFLECTION_REFINEMENTS 5 // [1 2 3 4 5 6 8 10]

// A ray on screen. at: where it is, screen coordinate and depth (w: its depth in the far terrain's projection); stepSize:
// from one step to the next; from: the screen coordinate of its start; steps: how many reach to its end; thickness: half of
// how far behind a surface still counts as on it (farThickness: in the far terrain's projection); missed: whether it has
// met no surface
struct AbzaScreenRay {
    vec4 at;
    vec4 stepSize;
    vec2 from;
    int steps;
    float thickness;
    float farThickness;
    bool missed;
};

// Lays a ray (viewPos and rayDir, in view space) on the screen, half a step in by noise
AbzaScreenRay abzaScreenRay(vec3 viewPos, vec3 rayDir, bool isHand, float noise) {
    AbzaScreenRay ray;
    ray.steps = SCREEN_SPACE_REFLECTION_STEP;
    ray.missed = true;

    vec4 projDirection = vec4(vec3(gbufferProjection[0].x, gbufferProjection[1].y, gbufferProjection[2].z) * rayDir, -rayDir.z);
    vec4 originProjPos = vec4(vec3(gbufferProjection[0].x, gbufferProjection[1].y, gbufferProjection[2].z) * viewPos, -viewPos.z);
    projDirection.xy += gbufferProjection[2].xy * rayDir.z;
    originProjPos.z += gbufferProjection[3].z;
    originProjPos.xy += gbufferProjection[2].xy * viewPos.z;
    #ifdef TAA
        vec2 taaOffsetScaled = taaOffset;
        #if SR_ENABLE
            taaOffsetScaled = upscaleRatio * taaOffsetScaled;
        #endif
        originProjPos.xy += taaOffsetScaled * originProjPos.w;
    #endif
    float traceLength = projIntersectionScreenEdge(originProjPos, projDirection);

    float originProjScale = 0.5 / originProjPos.w;
    ray.at = vec4(originProjPos.xyz * originProjScale + 0.5, 0.0);
    vec4 targetProjPos = originProjPos + projDirection * traceLength;
    float targetProjScale = 0.5 / targetProjPos.w;
    vec4 target = vec4(targetProjPos.xyz * targetProjScale + 0.5, 0.0);
    #if SR_ENABLE
        ray.at.st *= renderScale;
        target.st *= renderScale;
    #endif
    #ifdef LOD
        float farDirection = rayDir.z * projLod()[2].z;
        float originFarDepth = viewPos.z * projLod()[2].z + projLod()[3].z;
        ray.at.w = originFarDepth * originProjScale + 0.5;
        target.w = (originFarDepth + farDirection * traceLength) * targetProjScale + 0.5;
    #endif
    ray.from = ray.at.st;

    // Steps of a pixel at least
    ray.stepSize = (target - ray.at) / (float(ray.steps) - 1.0);
    float stepsToAPixel = texelSize.y * inversesqrt(dot(ray.stepSize.xy, ray.stepSize.xy));
    ray.at += max(noise + 0.1, stepsToAPixel) * ray.stepSize;
    ray.stepSize *= max(1.0, stepsToAPixel);
    ray.at.zw -= 2e-7;

    ray.thickness = max(0.001 * originProjScale, abs(ray.stepSize.z)) + 0.03 * float(isHand);
    ray.farThickness = max(0.01 * originProjScale, abs(ray.stepSize.w));
    return ray;
}

// How far a place of a ray lies in front of the surface on screen there, in depth
float abzaScreenAhead(vec4 at, float depth) {
    float ahead = depth - at.z;
    #ifdef LOD
        ahead = mix(ahead, -depth - at.w, float(depth < 0.0));
    #endif
    return ahead;
}

// Whether a place of a ray is past the screen's edges or in front of the near plane
bool abzaOffScreen(vec4 at) {
    return any(greaterThan(floatBitsToUint(at.st), floatBitsToUint(screenEdge))) || at.z < 0.0;
}

// Follows a ray for at most this many steps, until it meets a surface or leaves the screen
void abzaTraceScreen(inout AbzaScreenRay ray, int steps) {
    int i = 0;
    while (i < steps) {
        // Steps to a place behind a surface, and then the halved ones: inside the loop of the steps, each ray that the GPU works
        // on together would do those while the others wait (as in abzaCompanionTrace)
        float depth;
        bool behind = false;
        while (i < steps) {
            depth = abzaScreenDepth(ray.at.st);
            behind = ray.at.z > depth && floatBitsToUint(depth) < 0x3F800000u;
            #ifdef LOD
                behind = behind || (depth < 0.0 && ray.at.w > -depth);
            #endif
            if (behind || abzaOffScreen(ray.at)) {
                break;
            }
            ray.at += ray.stepSize;
            i++;
        }
        if (!behind) {
            return;
        }

        vec4 refined = ray.at;
        float stepScale = 0.5;
        for (int j = 0; j < SCREEN_SPACE_REFLECTION_REFINEMENTS; j++) {
            refined += signMul(stepScale, abzaScreenAhead(refined, depth)) * ray.stepSize;
            depth = abzaScreenDepth(refined.st);
            stepScale *= 0.5;
        }
        refined += 2.0 * stepScale * float(abzaScreenAhead(refined, depth) > 0.0) * ray.stepSize;
        depth = abzaScreenDepth(refined.st);

        bool onSurface = abs(refined.z - depth - ray.thickness) < ray.thickness && floatBitsToUint(depth) < 0x3F800000u;
        #ifdef LOD
            onSurface = onSurface || (abs(depth + 0.5) < 0.5 && abs(refined.w + depth - ray.farThickness) < ray.farThickness);
        #endif
        onSurface = onSurface && dot(ray.stepSize.st, refined.st - ray.from) > 0.0;
        if (onSurface && all(lessThan(floatBitsToUint(refined.st), floatBitsToUint(screenEdge)))) {
            ray.at = refined;
            ray.missed = false;
            return;
        }
        if (abzaOffScreen(ray.at)) {
            return;
        }
        ray.at += ray.stepSize;
        i++;
    }
}

// Where a ray is, in view space
vec3 abzaScreenRayPos(AbzaScreenRay ray) {
    vec3 pos = ray.at.xyz * 2.0;
    #ifdef TAA
        pos.st -= taaOffset;
    #endif
    #if SR_ENABLE
        pos.st *= upscaleRatio;
    #endif
    pos -= 1.0;
    #ifdef LOD
        if (ray.at.z >= 1.0) {
            pos.z = ray.at.w * 2.0 - 1.0;
            pos.xy *= vec2(projInvLod()[0].x, projInvLod()[1].y);
            pos.xy += projInvLod()[3].xy;
            float projectionScale = projLod()[3].z / (pos.z + projLod()[2].z);
            pos = vec3(pos.xy * projectionScale, -projectionScale);
        } else
    #endif
    {
        pos.xy *= vec2(gbufferProjectionInverse[0].x, gbufferProjectionInverse[1].y);
        pos.xy += gbufferProjectionInverse[3].xy;
        float projectionScale = gbufferProjection[3].z / (pos.z + gbufferProjection[2].z);
        pos = vec3(pos.xy * projectionScale, -projectionScale);
    }
    return pos;
}

#endif
