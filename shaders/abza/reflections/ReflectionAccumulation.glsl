//
//  ABZA Shader: rough reflections averaged over frames. Each frame a pixel traces one reflection ray (Composite0), or none, when
//  its tile waits its turn (abza/reflections/ReflectionRate.glsl); the average of the rays of the frames before is taken from where
//  the reflection was seen in the previous frame and averaged with it (ReflectionHistoryPass.comp), so the filter (Composite1 to 3)
//  blurs the average of up to 16 rays instead of one. The reflection is followed as an image seen through the surface, at the
//  reflection depth behind it (the way a mirror image moves as the view moves), over pixels checked to lie in the surface's plane
//  with about its smoothness. Smoother surfaces keep fewer frames, mirror-like ones none. While the camera moves, a surface
//  keeps only as many frames as its image takes to slide three tenths of its own blur against the surface (with every pixel tracing): the kept light lies
//  at one depth, the mean of what the rays met, so a lamp close by and the wall far behind it slide apart, and light kept
//  longer stays behind as a trail. Always on with reflections. The hand keeps its light in the same images by rules of
//  its own (abza/reflections/HandReflections.glsl).
//

#ifndef ABZA_REFLECTION_ACCUMULATION_GLSL
#define ABZA_REFLECTION_ACCUMULATION_GLSL

#ifdef REFLECTION
    #include "/abza/temporal/History.glsl"
    #include "/abza/reflections/ReflectionPlaces.glsl"
    #include "/abza/reflections/ReflectionRate.glsl"
    #include "/abza/temporal/KeptTexels.glsl"

    // Images (shaders.properties; places: abza/reflections/ReflectionPlaces.glsl). abzaRA: the kept reflection (rgb, and the
    // reflection depth in a), a pixel's own ray where nothing is kept, and in its third screen this frame's rays as Composite0
    // writes them. abzaRB: the surface's view distance (0: nothing kept), the rays averaged, the surface's smoothness and
    // direction (abzaRANormalCode).
    layout(rgba16f) uniform image2D abzaRA;
    layout(rgba16f) uniform image2D abzaRB;

    // Smoothness from which no history is kept, and the most rays kept on a rough surface
    #define ABZA_RA_SMOOTH_LIMIT 0.92
    #define ABZA_RA_MAX_RAYS 16.0
    // The share of its blur an image may slide against its surface over the frames kept
    #define ABZA_RA_SLIDE 0.3
    // The same on surfaces with a normal map, where the filter finds few pixels alike and kept frames are all that smooths, and
    // where tiles take turns to trace, as 4.0.0-beta had it everywhere
    #define ABZA_RA_SLIDE_WIDE 2.0

    bool abzaRAStored = false;

    void abzaRAStore(ivec2 texel, vec4 reflection, vec4 info) {
        abzaRAStored = true;
        imageStore(abzaRA, abzaRAWritten(texel), reflection);
        imageStore(abzaRB, abzaRAWritten(texel), info);
    }

    // Nothing kept at texel (abzaRB's view distance 0; abzaRA isn't read there)
    void abzaRAStoreNone(ivec2 texel) {
        abzaRAStored = true;
        imageStore(abzaRB, abzaRAWritten(texel), vec4(0.0));
    }

    // Pixels left without a reflection keep nothing for the next frame
    void abzaRAStoreNothing(ivec2 texel) {
        if (!abzaRAStored) {
            abzaRAStoreNone(texel);
        }
    }

    // The images start undefined (not cleared): a texel that holds no number reads as all zero, which keeps nothing
    vec4 abzaRALoadReflection(ivec2 texel) {
        vec4 reflection = imageLoad(abzaRA, abzaRARead(texel));
        return abzaHistorySound(reflection) ? reflection : vec4(0.0);
    }

    vec4 abzaRALoadInfo(ivec2 texel) {
        vec4 info = imageLoad(abzaRB, abzaRARead(texel));
        return abzaHistorySound(info) ? info : vec4(0.0);
    }

    bool abzaRAOnScreen(ivec2 texel) {
        return all(greaterThanEqual(texel, ivec2(0))) && all(lessThan(texel, ivec2(screenSize * screenEdge)));
    }

    // Screen coordinate in the previous frame of a point at viewPos in this frame's view (z > 0: behind the camera)
    vec3 abzaRAPrevCoord(vec3 viewPos) {
        vec3 prevView = abzaHistoryView(viewToWorldPos(viewPos));
        return vec3(abzaHistoryScreen(prevView), prevView.z);
    }

    // A surface's direction as a whole number up to 1024, to about 5 degrees, and back
    float abzaRANormalCode(vec3 normal) {
        vec2 steps = floor(encodeNormal(normal) * 31.0 + 0.5);
        return steps.x + steps.y * 32.0 + 1.0;
    }

    vec3 abzaRANormal(float code) {
        code -= 1.0;
        return decodeNormal(vec2(mod(code, 32.0), floor(code / 32.0)) / 31.0);
    }

    // Whether the previous frame's texel with abzaRB's info shows the surface at prevView (its point in that frame's view)
    // with this normal, in that view and in the world: in its plane, facing the same way (the other side of a block's edge lies in
    // the plane nearly), with about its smoothness
    bool abzaRASameSurface(ivec2 texel, vec4 info, vec3 prevView, vec3 prevNormal, vec3 worldNormal, float smoothness) {
        if (info.x <= 0.0 || info.y <= 0.0 || abs(info.z - smoothness) > 0.05 || dot(abzaRANormal(info.w), worldNormal) < 0.8) {
            return false;
        }
        vec2 ndc = (vec2(texel) + 0.5) * texelSize * 2.0 / screenEdge - 1.0;
        vec2 projScale = vec2(gbufferPreviousProjection[0].x, gbufferPreviousProjection[1].y);
        vec3 texelView = vec3((ndc + gbufferPreviousProjection[2].xy) / projScale * info.x, -info.x);
        return abs(dot(texelView - prevView, prevNormal)) <= 0.01 - 0.004 * prevView.z;
    }

    // Whether what was kept at a point (relative to this frame's camera) can hold: no jump, and the previous frame saw it from
    // within about 25 degrees of this frame's direction. From another one a surface reflects something else, which the other
    // histories needn't mind
    bool abzaRASeenAlike(vec3 worldPos) {
        vec3 before = worldPos + cameraMovement;
        float along = dot(worldPos, before);
        return !abzaHistoryJumped() && along > 0.0 && along * along > 0.82 * dot(worldPos, worldPos) * dot(before, before);
    }

    // This frame's rays around a pixel that traced one (own, w the reflection depth), averaged: its own and those of the eight
    // pixels around it that show the same surface. The filter's samples lie pixels apart, so without this no two of them share
    // a ray, and what a few frames keep while the camera moves is grain
    vec4 abzaRaysAround(ivec2 texel, GbufferData data, vec4 own) {
        vec4 sum = own;
        float count = 1.0;
        float roughness = pow2(1.0 - data.smoothness);
        for (int i = 0; i < 9; i++) {
            ivec2 other = texel + ivec2(i % 3, i / 3) - 1;
            if (i == 4 || !abzaRAOnScreen(other)) {
                continue;
            }
            vec4 ray = imageLoad(abzaRA, abzaRARays(other));
            vec3 surface = texelFetch(colortex1, other, 0).xyz;
            // (0 and below: no ray of its own, the hand's, or a reflection that isn't blurred)
            bool same = ray.w > 0.0 && dot(decodeNormal(surface.xy), data.normal) > 0.999 && abs(pow2(1.0 - unpack2x8Bit(surface.z).x) - roughness) < 0.01;
            if (same && abzaHistorySound(ray)) {
                sum += ray;
                count += 1.0;
            }
        }
        return sum / count;
    }

    // current: this frame's reflection at an opaque surface's pixel as Composite0 traced it (w the reflection depth), or w below 0
    // where the pixel's tracer answers for it this frame (no ray of its own); depth: the surface's, past 1 on far terrain. Keeps
    // its average with the frames before, which the filter reads. Where nothing was kept the filter reads current, and takes the
    // tracer's for a w below 0.
    void abzaReflectionAccumulate(ivec2 texel, GbufferData data, float depth, vec4 current) {
        bool traced = current.w >= 0.0;
        float smoothness = data.smoothness;
        if (smoothness >= ABZA_RA_SMOOTH_LIMIT) {
            return;
        }
        if (current.w > 0.0) {
            current = abzaRaysAround(texel, data, current);
        }

        // The surface point and its plane in the previous frame's view
        vec2 coord = (vec2(texel) + 0.5) * texelSize;
        vec3 viewPos = screenToViewPos(coord, depth);
        #ifdef LOD
            if (depth > 1.0) {
                viewPos = screenToViewPosLod(coord, depth - 1.0);
            }
        #endif
        vec3 worldPos = viewToWorldPos(viewPos);
        vec3 prevView = abzaHistoryView(worldPos);
        vec3 worldNormal = mat3(gbufferModelViewInverse) * data.geoNormal;
        vec3 prevNormal = mat3(gbufferPreviousModelView) * worldNormal;
        vec3 surfaceCoord = abzaRAPrevCoord(viewPos);

        // The reflection depth: the kept average at the surface point, else this frame's ray's
        float reflectionDepth = traced ? current.w : 0.0;
        ivec2 surfaceTexel = ivec2(floor(surfaceCoord.xy * screenSize));
        if (surfaceCoord.z < 0.0 && abzaRAOnScreen(surfaceTexel) && abzaRALoadInfo(surfaceTexel).x > 0.0) {
            reflectionDepth = abzaRALoadReflection(surfaceTexel).w;
        }
        reflectionDepth *= far;

        // Where the reflected image was seen in the previous frame
        float surfaceDistance = length(viewPos);
        vec3 imageCoord = abzaRAPrevCoord(viewPos * (1.0 + reflectionDepth / surfaceDistance));
        vec2 prevCoord = imageCoord.z < 0.0 ? imageCoord.xy : surfaceCoord.xy;

        // The previous frame's four pixels around it, each kept only if it shows the same surface
        vec2 prevPos = prevCoord * screenSize - 0.5;
        ivec2 corner = ivec2(floor(prevPos));
        vec2 blend = prevPos - vec2(corner);
        vec4 history = vec4(0.0);
        float rays = 0.0;
        float totalWeight = 0.0;
        if (prevView.z < 0.0 && abzaRASeenAlike(worldPos)) {
            for (int i = 0; i < 4; i++) {
                ivec2 offset = ivec2(i & 1, i >> 1);
                ivec2 prevTexel = corner + offset;
                if (!abzaRAOnScreen(prevTexel)) {
                    continue;
                }
                vec4 info = abzaRALoadInfo(prevTexel);
                if (!abzaRASameSurface(prevTexel, info, prevView, prevNormal, worldNormal, smoothness)) {
                    continue;
                }
                float weight = abzaCornerWeight(blend, offset);
                history += abzaRALoadReflection(prevTexel) * weight;
                rays += info.y * weight;
                totalWeight += weight;
            }
        }

        vec4 info = vec4(-viewPos.z, 1.0, smoothness, abzaRANormalCode(worldNormal));
        if (totalWeight < 0.05) {
            // Nothing kept here: this frame's ray starts the history
            if (traced) {
                abzaRAStore(texel, current, info);
            }
            return;
        }
        history /= totalWeight;
        rays /= totalWeight;

        if (traced) {
            // How many rays to keep: fewer on smoother surfaces, and while the camera moves as many as the frames in which the
            // image slides that share of the reflection's blur on screen (the GGX lobe's width seen at the image's depth)
            // against the surface, or half a pixel, which nobody sees
            float maxRays = mix(ABZA_RA_MAX_RAYS, 2.0, smoothstep(0.5, ABZA_RA_SMOOTH_LIMIT, smoothness));
            if (imageCoord.z < 0.0 && surfaceCoord.z < 0.0) {
                float slide = length((imageCoord.xy - surfaceCoord.xy) * screenSize);
                float blur = pow2(1.0 - smoothness) * reflectionDepth / (surfaceDistance + reflectionDepth) * 0.5 * screenSize.y * screenEdge.y * gbufferProjection[1].y;
                #if ROUGH_REFLECTION_RATE > 1
                    float share = ABZA_RA_SLIDE_WIDE;
                #else
                    float share = dot(data.normal, data.geoNormal) > 0.9999 ? ABZA_RA_SLIDE : ABZA_RA_SLIDE_WIDE;
                #endif
                maxRays = min(maxRays, 1.0 + max(share * blur, 0.5) / max(slide, 1e-3));
            }
            rays = min(rays + 1.0, max(maxRays, 1.0));
            history = vec4(mix(history.rgb, current.rgb, 1.0 / rays), current.w > 0.0 ? mix(history.w, current.w, 1.0 / rays) : history.w);
        }
        info.y = rays;
        abzaRAStore(texel, history, info);
    }
#endif

#endif
