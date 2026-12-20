//
//  ABZA Shader: realistic clouds at half resolution
//

// colortex8: cloud light added over the background (rgb), and how much the clouds cover the background (a)
// colortex9: the cloud's transmittance-weighted mean distance in blocks, -1 for none (r), the distance of its first hit
// (g; both at most ABZA_CLOUD_DEPTH_MAX), how far along the ray the clouds were marched (b: ABZA_CLOUD_DEPTH_MAX where
// nothing cut the march short), the frame tag and the texel's weight as history (a, abzaCloudTag): after n frames marched
// and averaged n / (n + 1), up to the share of the past each new frame keeps; 0.99 times its history's where kept from
// earlier frames, 0 where not computed
//
// A texel holds the clouds of its ray as if nothing near the camera were in the way (a cockpit, the held item, a mob, a
// post), so what such a surface uncovers next frame has its clouds already; abzaHalfResClouds gives each pixel only the
// part of them in front of its own surface.

uniform sampler2D colortex8;
uniform sampler2D colortex9;

// Largest cloud depth colortex9 holds (half float), beyond every surface the far terrain draws
#define ABZA_CLOUD_DEPTH_MAX 60000.0
// Surfaces nearer than this (blocks) don't end the march behind them
#define ABZA_CLOUD_NEAR_SURFACE 64.0
// Two marches count as having gone as far as each other within this ratio
#define ABZA_CLOUD_REACH_RATIO 0.8

// What deferred13_a (abza/sky/CloudMarch.comp) did with a texel this frame, in abzaCloudRawInfo's a: its clouds are hidden,
// marched, or left to the marched texels around it and its history. abzaCloudRaw and the rest of abzaCloudRawInfo are
// colortex8's and colortex9's channels from this frame's march alone.
#define ABZA_CLOUD_HIDDEN 0.0
#define ABZA_CLOUD_MARCHED 1.0
#define ABZA_CLOUD_CARRIED 2.0

#if defined ABZA_CLOUD_MARCH || defined ABZA_CLOUD_PASS
    // What the clouds drift by, in this frame and the last, in turn by frame parity: Shaders Companion's wind offset (xy, 0
    // without its clouds), the clouds' clock and the frame (written by abza/sky/CloudMarch.comp)
    layout(std430, binding = 4) buffer abzaCloudDriftBuffer {
        vec4 abzaCloudDriftStates[2];
    };
#endif

// The frame a texel was written in (modulo 4; abzaFrameTag) with its weight as history in the fraction
float abzaCloudTag(int frame, float weight) {
    return float(frame & 3) + 0.5 * clamp(weight, 0.0, 1.0);
}

float abzaCloudTagWeight(float tag) {
    return fract(tag) * 2.0;
}

// The camera in the planet-centred space of the atmosphere and clouds
vec3 abzaPlanetCamera() {
    return gbufferModelViewInverse[3].xyz + vec3(0.0, abzaCameraRadius(), 0.0);
}

// Distance along a view ray to where it enters the realistic cloud layer, as in realisticCloud: the layer along the
// ray's own direction, the planet hit (planetIntersectionData's z) as given; Shaders Companion's layer while its clouds
// are drawn (0 from inside it)
float abzaCloudStart(vec3 worldDir, float planetIntersection, out bool hit) {
    #ifdef ABZA_COMPANION_CLOUDS
        if (abzaCompanionClouds()) {
            return abzaCCLayerStart(gbufferModelViewInverse[3].xyz, worldDir, planetIntersection, hit);
        }
    #endif
    vec3 planetCamera = abzaPlanetCamera();
    float RdotP = dot(planetCamera, worldDir);
    float RdotP2 = RdotP * RdotP - dot(planetCamera, planetCamera);
    float cameraRadius = planetCamera.y;
    vec2 bottom = raySphereIntersection(RdotP, RdotP2, -pow2(cloudBottomHeight));
    vec2 top = raySphereIntersection(RdotP, RdotP2, -pow2(cloudTopHeight));
    if (cameraRadius < cloudBottomHeight) {
        hit = planetIntersection < 0.0;
        return bottom.y;
    }
    hit = cameraRadius < cloudTopHeight || top.y > 0.0;
    return top.x * clamp((cameraRadius - cloudTopHeight) * 1e+10, 0.0, 1.0);
}

#if defined ABZA_CLOUD_MARCH
    // Whether a view ray from worldPos (relative to the camera) reaches the realistic cloud layer, by the test
    // realisticCloud makes (libs/Cloud.glsl) with no surface behind (backDepth 0); intersectionData as
    // planetIntersectionData gives it
    bool abzaCloudLayerHit(vec3 worldPos, vec3 worldDir, vec3 intersectionData) {
        #ifdef ABZA_COMPANION_CLOUDS
            if (abzaCompanionClouds()) {
                bool hit;
                abzaCCLayerStart(worldPos, worldDir, intersectionData.z, hit);
                return hit;
            }
        #endif
        vec3 cloudPos = worldPos;
        cloudPos.y += abzaCameraRadius();
        #ifdef SMOOTH_HORIZON
            intersectionData.x = dot(cloudPos, worldDir);
            intersectionData.y = intersectionData.x * intersectionData.x - dot(cloudPos, cloudPos);
        #endif
        if (cloudPos.y < cloudBottomHeight) {
            return intersectionData.z < 0.0;
        }
        vec2 cloudTopIntersection = raySphereIntersection(intersectionData.x, intersectionData.y, -pow2(cloudTopHeight));
        return cloudPos.y < cloudTopHeight || cloudTopIntersection.y > 0.0;
    }

    // Whether a point (relative to the camera) lies below the cloud layer
    bool abzaBelowClouds(vec3 worldPos) {
        #ifdef ABZA_COMPANION_CLOUDS
            if (abzaCompanionClouds()) {
                return abzaCCHeight(worldPos) < abzaCC.base;
            }
        #endif
        worldPos.y += abzaCameraRadius();
        return dot(worldPos, worldPos) < pow2(cloudBottomHeight);
    }

    // The solid surfaces of this texel's four full-resolution pixels. True when the camera and all four are below the
    // cloud layer, so no ray in the texel reaches a cloud. farthest: the farthest one's distance, 0 where one is sky.
    bool abzaCloudsHidden(ivec2 fullTexel, out float farthest) {
        vec3 eye = gbufferModelViewInverse[3].xyz;
        bool hidden = abzaBelowClouds(eye);
        farthest = 0.0;
        for (int i = 0; i < 4; i++) {
            ivec2 texel = fullTexel + ivec2(i & 1, i >> 1);
            vec2 coord = (vec2(texel) + 0.5) * texelSize;
            float depth = texelFetch(depthtex1, texel, 0).r;
            vec3 viewPos;
            if (depth == 1.0) {
                #ifdef LOD
                    float lodDepth = getLodDepthSolidDeferred(coord);
                    if (lodDepth >= 1.0) {
                        farthest = 0.0;
                        return false;
                    }
                    viewPos = screenToViewPosLod(coord, lodDepth);
                #else
                    farthest = 0.0;
                    return false;
                #endif
            } else {
                viewPos = screenToViewPos(coord, depth);
            }
            farthest = max(farthest, length(viewPos));
            hidden = hidden && abzaBelowClouds(eye + mat3(gbufferModelViewInverse) * viewPos);
        }
        return hidden;
    }

#elif defined ABZA_CLOUD_PASS
    uniform sampler2D abzaCloudRawTex;
    uniform sampler2D abzaCloudRawInfoTex;

    #include "/abza/temporal/History.glsl"

    // Share of the previous frames' clouds in each new march
    const float abzaCloudHistoryWeight = 0.9;

    // The octaves of the pack's own clouds drift at rates of their own: together they move by about this much of the first's
    const float abzaCloudDriftShare = 0.4;

    // How far the clouds have drifted since the last frame (blocks), 0 where that isn't known
    vec3 abzaCloudsMoved() {
        vec4 now = abzaCloudDriftStates[frameCounter & 1];
        vec4 last = abzaCloudDriftStates[(frameCounter + 1) & 1];
        if (last.w != now.w - 1.0) {
            return vec3(0.0);
        }
        #ifdef ABZA_COMPANION_CLOUDS
            if (abzaCompanionClouds()) {
                // (the offset starts over after 65536 blocks)
                return vec3(mod(now.xy - last.xy + 32768.0, 65536.0) - 32768.0, 0.0).xzy;
            }
        #endif
        return vec3(-abzaCloudDriftShare * (now.z - last.z) * abzaCloudVelocity, 0.0).xzy;
    }

    // The previous frame's clouds at the same point of the sky (colortex8 and colortex9 before this pass writes them) for a
    // texel's ray, reprojected at rayLength and by their own drift: their light and cover, their mean and first-hit distances (-1 for none), their
    // weight as history (0 where none of the four texels holds clouds). Texels from another frame are ignored, and those
    // whose march ended at a nearer or farther surface than this one's (reach), unless their cloud hides what lies behind
    // it. slide: how far the camera's own movement and the drift shift the clouds on screen, the nearer ones of this texel's
    // and the history's, in half-resolution texels.
    float abzaCloudHistory(vec2 coord, float rayLength, float reach, out vec4 light, out vec2 depths, out float slide) {
        light = vec4(0.0);
        depths = vec2(-1.0);
        vec3 moved = abzaCloudsMoved();
        vec3 worldDir = normalize(mat3(gbufferModelViewInverse) * projectionToViewPos(vec3(coord * 2.0 - 1.0, 1.0)));
        vec3 worldPos = gbufferModelViewInverse[3].xyz + worldDir * rayLength;
        vec2 prevCoord;
        if (!abzaHistoryPlace(worldPos, moved, screenSize * 0.5, prevCoord, slide) || dot(moved, moved) > 65536.0) {
            return 0.0;
        }
        vec2 halfPos = prevCoord * screenSize * 0.5 - 0.5;
        ivec2 corner = ivec2(floor(halfPos));
        vec2 blend = halfPos - vec2(corner);
        ivec2 lastTexel = ivec2(screenSize * 0.5) - 1;
        float prevTag = abzaFrameTag(frameCounter - 1, 4);
        vec2 depthSum = vec2(0.0);
        float coverSum = 0.0;
        float totalWeight = 0.0;
        for (int i = 0; i < 4; i++) {
            ivec2 offset = ivec2(i & 1, i >> 1);
            ivec2 texel = clamp(corner + offset, ivec2(0), lastTexel);
            vec4 prevLight = texelFetch(colortex8, texel, 0);
            vec4 prevInfo = texelFetch(colortex9, texel, 0);
            if (!abzaHistorySound(prevLight) || !abzaHistorySound(prevInfo)) {
                continue;
            }
            float weight = abzaCornerWeight(blend, offset) * abzaCloudTagWeight(prevInfo.a) * float(floor(prevInfo.a) == prevTag);
            float nearer = min(prevInfo.b, reach);
            bool sameReach = nearer > ABZA_CLOUD_REACH_RATIO * max(prevInfo.b, reach);
            bool opaque = prevLight.a > 0.97 && 2.0 * prevInfo.r - prevInfo.g < nearer;
            weight *= float(sameReach || opaque);
            // Clouds much nearer than this texel's: they have moved off it
            weight *= prevInfo.r > 0.0 && prevInfo.r < 0.7 * rayLength ? 1.0 - abzaHistoryHold(slide * rayLength / prevInfo.r) : 1.0;
            light += prevLight * weight;
            if (prevInfo.r > 0.0) {
                depthSum += prevInfo.rg * (prevLight.a * weight);
                coverSum += prevLight.a * weight;
            }
            totalWeight += weight;
        }
        if (totalWeight < 1e-3) {
            return 0.0;
        }
        light /= totalWeight;
        if (coverSum > 1e-4 * totalWeight) {
            depths = depthSum / coverSum;
            slide *= max(rayLength / depths.y, 1.0);
        }
        return totalWeight;
    }
#else
    // Blends the half-resolution clouds over the background at this pixel: bilinear over the computed half-resolution texels
    // (over 4 x 4 of them where they are only a few frames old, which the march's noise still shows in),
    // of each the part in front of the pixel's surface (backDepth, 0 for sky). cover: how much they cover translucent
    // surfaces behind them; cloudDepths: their mean and first-hit distances, -1 for none.
    vec4 abzaHalfResClouds(vec3 baseColor, vec3 worldDir, float planetIntersection, float backDepth, out float cover, out vec2 cloudDepths) {
        cover = 0.0;
        cloudDepths = vec2(-1.0);
        bool hit;
        float start = abzaCloudStart(worldDir, planetIntersection, hit);
        if (!hit || (backDepth > 1e-5 && start >= backDepth)) {
            return vec4(baseColor, 0.0);
        }
        vec2 halfPos = gl_FragCoord.xy * 0.5 - 0.5;
        ivec2 corner = ivec2(floor(halfPos));
        ivec2 lastTexel = ivec2(screenSize * 0.5) - 1;
        vec4 ages = fract(textureGather(colortex9, (vec2(corner) + 1.0) * texelSize, 3)) * 2.0;
        float radius = mix(2.0, 1.0, smoothstep(0.55, 0.8, min(min(ages.x, ages.y), min(ages.z, ages.w))));
        int extra = radius > 1.0 ? 1 : 0;
        float surface = backDepth > 1e-5 ? backDepth : ABZA_CLOUD_DEPTH_MAX;
        vec4 clouds = vec4(0.0);
        vec2 depths = vec2(0.0);
        float depthWeight = 0.0;
        float totalWeight = 0.0;
        for (int y = -extra; y <= 1 + extra; y++)
        for (int x = -extra; x <= 1 + extra; x++) {
            ivec2 texel = clamp(corner + ivec2(x, y), ivec2(0), lastTexel);
            vec4 light = texelFetch(colortex8, texel, 0);
            vec4 info = texelFetch(colortex9, texel, 0);
            vec2 axisWeight = max(1.0 - abs(vec2(corner + ivec2(x, y)) - halfPos) / radius, vec2(0.0));
            float weight = axisWeight.x * axisWeight.y * abzaCloudTagWeight(info.a);
            // A texel whose march ended at a surface nearer than this pixel's may lack clouds the pixel sees
            weight *= info.b < ABZA_CLOUD_REACH_RATIO * surface && surface > ABZA_CLOUD_NEAR_SURFACE ? 1e-2 : 1.0;
            // A march that ended about at this pixel's surface holds just its clouds
            bool whole = backDepth <= 1e-5 || (info.b < ABZA_CLOUD_DEPTH_MAX * 0.9 && backDepth > 0.95 * info.b);
            clouds += light * (whole ? weight : weight * abzaCloudShare(info.rg, backDepth));
            if (info.r > 0.0) {
                depths += info.rg * (light.a * weight);
                depthWeight += light.a * weight;
            }
            totalWeight += weight;
        }
        if (totalWeight < 1e-6) {
            return vec4(baseColor, 0.0);
        }
        clouds /= totalWeight;
        if (depthWeight > 1e-4 * totalWeight) {
            cloudDepths = depths / depthWeight;
        }
        cover = clouds.a;
        #ifdef ABZA_COMPANION_CLOUDS
            if (!abzaCompanionClouds())
        #endif
        {
            // libs/Cloud.glsl's clouds cover translucent surfaces by their density with the distance's fade, and the
            // background by 2.7 times that fade, at most 1
            float fade = exp(-start / CLOUD_REALISTIC_FADE_DISTANCE);
            cover *= fade / clamp(fade * 2.7, 1e-4, 1.0);
        }
        return vec4(baseColor * (1.0 - clouds.a) + clouds.rgb, cover);
    }
#endif
