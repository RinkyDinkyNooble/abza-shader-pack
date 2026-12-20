//
//  ABZA Shader: the reflections on the hand and what it holds, averaged apart from the world's (libs/ReflectionFilter.glsl), so that
//  neither takes the other's light. Each frame every pixel of the hand traces a ray (Composite0). They are averaged over a square of
//  pixels, each counted alike, in three passes of 4 x 4 samples: 16 x 16 pixels (Composite1, Composite2), which Composite2 averages
//  with what was kept of the frames before at the hand's own place on screen (abzaHandAccumulate), and then 4 x 4 such squares
//  (Composite3). The directions of the rays (abza/reflections/ReflectionRays.glsl) repeat over such squares: wherever one lies, it
//  holds the same even spread of them.
//
//  The w beside the light is below 0 on the hand: after Composite0 the ray's length (abzaHandMark), after Composite1 how many rays
//  were found and their length (abzaPackRays), after Composite2 the distance of the surface along the view and how far its light can
//  be trusted (abzaPackDistance).
//

#ifndef ABZA_HAND_REFLECTIONS_GLSL
#define ABZA_HAND_REFLECTIONS_GLSL

// A ray's length on the hand, as Composite0 writes it and back; -1 stands for a pixel of the world without a ray of its own
// (ABZA_REFLECTION_SHARED)
float abzaHandMark(float reflectionDepth) {
    return -2.0 - reflectionDepth;
}

bool abzaHandMarked(float data) {
    return data <= -2.0;
}

float abzaHandDepth(float data) {
    return -2.0 - data;
}

#if defined ABZA_HAND_RAYS || defined ABZA_HAND_KEEP || defined ABZA_HAND_WIDE
    // Pixels across the square for a surface of this smoothness, 0 where its reflection isn't blurred
    int abzaHandWidth(float smoothness) {
        float spread = pow2(1.0 - smoothness) * 20.0;
        return spread < 0.09 ? 0 : spread < 0.1875 ? 8 : spread < 0.375 ? 16 : spread < 0.75 ? 32 : 64;
    }

    // The surface of a pixel, as far as the averages tell them apart
    struct AbzaHandSurface {
        vec3 normal;
        float smoothness;
        float roughness;
    };

    AbzaHandSurface abzaHandSurface(ivec2 texel) {
        vec3 data = texelFetch(colortex1, texel, 0).xyz;
        float smoothness = unpack2x8Bit(data.z).x;
        return AbzaHandSurface(decodeNormal(data.xy), smoothness, pow2(1.0 - smoothness));
    }

    // How much of a sample's reflection is the pixel's too, 0 to 1
    float abzaHandWeight(AbzaHandSurface own, AbzaHandSurface other) {
        float weight = 100.0 / max(own.roughness, 1e-5) * log2(max(dot(own.normal, other.normal), 1e-6)) + 100.0 * log2(1.0 - abs(own.roughness - other.roughness));
        return clamp(exp2(weight), 0.0, 1.0) * step(0.0025, other.smoothness);
    }

    // A sample's place, moved in by the square's width where it lies past the screen's edge
    ivec2 abzaHandInside(ivec2 texel, int width) {
        ivec2 size = ivec2(screenSize * screenEdge);
        return texel + width * (ivec2(lessThan(texel, ivec2(0))) - ivec2(greaterThanEqual(texel, size)));
    }

    // How many rays (whole numbers up to 15) and their length (up to 2, to 0.7%) in one number above 0
    float abzaPackRays(float rays, float reflectionDepth) {
        return exp2(floor(min(rays + 0.5, 15.0)) - 8.0) * (1.0 + clamp(log2(1.0 + reflectionDepth * 1023.0) / 11.0, 0.0, 0.999));
    }

    vec2 abzaUnpackRays(float data) {
        uint bits = floatBitsToUint(data);
        float depth = uintBitsToFloat((bits & 0x007FFFFFu) | 0x3F800000u) - 1.0;
        return vec2(float(int(bits >> 23u) - 119), (exp2(depth * 11.0) - 1.0) / 1023.0);
    }

    // A surface's distance along the view (1/32 to 32768 blocks, to 0.4%) and how far its light can be trusted (above 0 up to 1, in
    // eight steps) in one number above 0: the bits of a 16 bit float
    float abzaPackDistance(float viewDistance, float trust) {
        uint code = uint(clamp(log2(viewDistance) * 192.0 + 960.5, 0.0, 3839.0)) + 3840u * uint(clamp(sqrt(trust) * 7.5, 0.0, 7.0));
        return uintBitsToFloat((code + 115712u) << 13u);
    }

    vec2 abzaUnpackDistance(float data) {
        uint code = (floatBitsToUint(data) >> 13u) - 115712u;
        float trust = (float(code / 3840u) + 0.5) / 7.5;
        return vec2(exp2((float(code % 3840u) - 960.0) / 192.0), trust * trust);
    }

    // The length that stands for several reflections goes by how bright each is: what one sees move is the bright part
    float abzaHandLight(vec3 light) {
        return dot(light, vec3(1.0)) + 1e-3;
    }
#endif

#ifdef ABZA_HAND_RAYS
    // Composite1: the mean of the rays among 4 x 4 pixels, 4 apart (2 on smoother surfaces), around a pixel of the hand. own: its ray
    vec4 abzaHandRays(ivec2 texel, vec4 own) {
        vec4 light = vec4(0.0);
        float lights = 0.0;
        float found = 0.0;
        #if REFLECTION_FILTER > 0 && !defined COMPANION_DEBUG_VIEW
            AbzaHandSurface surface = abzaHandSurface(texel);
            int width = min(abzaHandWidth(surface.smoothness), 16);
            int stepSize = width >> 2;
            if (width > 0) {
                for (int i = 0; i < 4; i++) {
                    for (int j = 0; j < 4; j++) {
                        ivec2 sampleTexel = abzaHandInside(texel + (ivec2(i, j) * 2 - 3) * stepSize / 2, width);
                        vec4 sampleData = abzaKeptRay(sampleTexel);
                        if (!abzaHandMarked(sampleData.w)) {
                            continue;
                        }
                        float weight = abzaHandWeight(surface, abzaHandSurface(sampleTexel));
                        float share = weight * abzaHandLight(sampleData.rgb);
                        light += vec4(sampleData.rgb * weight, abzaHandDepth(sampleData.w) * share);
                        lights += share;
                        found += weight;
                    }
                }
            }
        #endif
        return found > 0.05 ? vec4(light.rgb / found, -abzaPackRays(max(found, 1.0), light.w / lights)) : vec4(own.rgb, -abzaPackRays(1.0, abzaHandDepth(own.w)));
    }
#endif

#ifdef ABZA_HAND_KEEP
    // The share of its lobe's width the image on the hand may stay behind while it slides, and the most rays kept where the light has
    // changed
    #define ABZA_RA_HAND_LAG 0.2
    #define ABZA_RA_HAND_CHANGED_RAYS 4.0

    // The last frame's jitter, in screen coordinates (as Deferred0 has it)
    #if SR_ENABLE && SR_ALGO_SUPPORTS_JITTER
        uniform vec2 SRPreviousJitterOffset;
        vec2 prevTaaOffset = SRPreviousJitterOffset * texelSize * vec2(1.0, -1.0);
    #else
        uniform vec2 prevTaaOffset;
    #endif

    // Whether the previous frame's texel with abzaRB's info shows the hand at this distance along the view, facing the same way
    // in view space, with about this smoothness
    bool abzaRASameHand(vec4 info, float viewDistance, vec3 viewNormal, float smoothness) {
        if (info.x >= 0.0 || info.y <= 0.0 || abs(info.z - smoothness) > 0.05 || abs(info.x + viewDistance) > 0.01 + 0.03 * viewDistance) {
            return false;
        }
        return dot(abzaRANormal(info.w), viewNormal) >= 0.9;
    }

    // The hand and what it holds have no place in the world: their light is kept where the hand's point was on screen a frame
    // ago, by its own sway against the camera. abzaRB's view distance below 0 marks a texel as the hand's: the hand takes no
    // other, and no other surface takes it (abzaRASameSurface). abzaRA's a holds the light's mean over the last 3 frames.
    // reflection: this frame's at a pixel of the hand, the mean of the rays around it (w their length in far); rays: how many of
    // them there are for each pixel, afterwards how many the returned light stands on; depth: as drawn, in the hand's range
    vec4 abzaHandAccumulate(ivec2 texel, GbufferData data, float depth, vec4 reflection, inout float rays) {
        if (rays <= 0.0) {
            abzaRAStoreNone(texel);
            return reflection;
        }
        vec2 coord = (vec2(texel) + 0.5) * texelSize;
        vec3 viewPos = screenToViewPos(coord, depth / MC_HAND_DEPTH - 0.5 / MC_HAND_DEPTH + 0.5);
        // The point a frame ago (Deferred0, getPrevCoord)
        vec3 prevView = viewPos;
        #ifndef TEMPORAL_IGNORE_HAND_ANIMATION
            vec2 sway = abzaKeptPair(ABZA_KEPT_HAND_SWAY);
            prevView -= gbufferModelView[3].xyz;
            prevView = rotation(vec4(0.0, sin(sway.x * 0.5), 0.0, cos(sway.x * 0.5))) * rotation(vec4(sin(sway.y * 0.5), 0.0, 0.0, cos(sway.y * 0.5))) * prevView;
            prevView += gbufferPreviousModelView[3].xyz;
        #endif
        // (the texels of that frame showed the hand shifted by its jitter: read where this point was drawn, or a pixel beside the
        // border of two parts finds the other part in some frames, starts over and shows as a seam in a turn)
        vec2 prevCoord = viewToProjectionPos(prevView).xy * 0.5 + 0.5;
        #ifdef TAA
            prevCoord += prevTaaOffset;
        #endif
        vec2 prevPos = prevCoord * screenSize - 0.5;
        ivec2 corner = ivec2(floor(prevPos));
        vec2 blend = prevPos - vec2(corner);
        vec4 history = vec4(0.0);
        float kept = 0.0;
        float totalWeight = 0.0;
        if (!abzaHistoryJumped() && prevView.z < 0.0) {
            for (int i = 0; i < 4; i++) {
                ivec2 offset = ivec2(i & 1, i >> 1);
                ivec2 prevTexel = corner + offset;
                if (!abzaRAOnScreen(prevTexel)) {
                    continue;
                }
                vec4 info = abzaRALoadInfo(prevTexel);
                if (!abzaRASameHand(info, -prevView.z, data.geoNormal, data.smoothness)) {
                    continue;
                }
                float weight = abzaCornerWeight(blend, offset);
                history += abzaRALoadReflection(prevTexel) * weight;
                kept += info.y * weight;
                totalWeight += weight;
            }
        }
        float light = abzaHandLight(reflection.rgb);
        vec4 info = vec4(viewPos.z, rays, data.smoothness, abzaRANormalCode(data.geoNormal));
        if (totalWeight < 0.05) {
            abzaRAStore(texel, vec4(reflection.rgb, light), info);
            return reflection;
        }
        history /= totalWeight;
        kept /= totalWeight;

        // How many rays to keep: fewer on smoother surfaces, where the image slides over the hand, by the angle the mirrored
        // direction turned in the world and the camera's movement seen from where the light comes from, against the lobe's width,
        // and where the last frames' light is far from what is kept
        float maxRays = mix(ABZA_RA_MAX_RAYS, 4.0, smoothstep(0.5, 0.87, data.smoothness));
        #ifdef ABZA_TEST_HAND_KEEP
            // Test only (tools/gltest/handcauses.py): so many rays kept, however the view moves and the light changes
            maxRays = float(ABZA_TEST_HAND_KEEP);
            float quick = light;
        #else
            vec3 mirrored = reflect(normalize(viewPos), data.normal);
            float slide = length(mat3(gbufferModelViewInverse) * mirrored - mirrored * mat3(gbufferPreviousModelView)) +
                length(cameraMovement) / max(reflection.w * far, 1.0);
            float worth = 1.0;
            #ifdef ABZA_TEST_HAND_FRAMES
                // Test only (tools/gltest/handcauses.py): both limits in frames, each worth the rays this frame brought the pixel
                worth = rays;
            #endif
            maxRays = min(maxRays, worth * (1.0 + ABZA_RA_HAND_LAG * pow2(1.0 - data.smoothness) / max(slide, 1e-6)));
            float quick = mix(history.w, light, 1.0 / min(kept + 1.0, 3.0));
            float slow = abzaHandLight(history.rgb);
            maxRays = mix(maxRays, min(maxRays, worth * ABZA_RA_HAND_CHANGED_RAYS), smoothstep(0.2, 0.5, abs(quick - slow) / max(quick, slow)));
        #endif
        kept = min(kept + rays, max(maxRays, rays));
        history = vec4(mix(history.rgb, reflection.rgb, min(rays / kept, 1.0)), quick);
        rays = kept;
        info.y = kept;
        abzaRAStore(texel, history, info);
        return vec4(history.rgb, reflection.w);
    }

    // Composite2: the rest of the square, 4 x 4 pixels next to each other (2 x 2 on smoother surfaces), averaged with the frames
    // before. own: the pixel after Composite1
    vec4 abzaHandSquare(ivec2 texel, vec4 own) {
        vec4 reflection = vec4(0.0);
        float lights = 0.0;
        float rays = 0.0;
        int side = 1;
        #if REFLECTION_FILTER > 0 && !defined COMPANION_DEBUG_VIEW
            AbzaHandSurface surface = abzaHandSurface(texel);
            side = clamp(abzaHandWidth(surface.smoothness) >> 2, 1, 4);
        #endif
        for (int i = 0; i < side; i++) {
            for (int j = 0; j < side; j++) {
                ivec2 sampleTexel = abzaHandInside(texel + ivec2(i, j) - (side - 1) / 2, side);
                vec4 sampleData = texelFetch(colortex4, sampleTexel, 0);
                if (sampleData.w >= 0.0) {
                    continue;
                }
                vec2 found = abzaUnpackRays(-sampleData.w);
                #if REFLECTION_FILTER > 0 && !defined COMPANION_DEBUG_VIEW
                    found.x *= side > 1 ? abzaHandWeight(surface, abzaHandSurface(sampleTexel)) : 1.0;
                #endif
                float share = found.x * abzaHandLight(sampleData.rgb);
                reflection += vec4(sampleData.rgb * found.x, found.y * share);
                lights += share;
                rays += found.x;
            }
        }
        reflection = rays > 0.0 ? vec4(reflection.rgb / rays, max(reflection.w / lights, 1e-4)) : vec4(own.rgb, 1e-4);
        rays *= side > 1 ? 1.0 / float(16 * side * side) : 1.0;
        GbufferData data = getGbufferData(texel, (vec2(texel) + 0.5) * texelSize);
        #ifdef FIX_HAND_KEPT
            if (data.smoothness < ABZA_RA_SMOOTH_LIMIT) {
                reflection = abzaHandAccumulate(texel, data, data.depth, reflection, rays);
            }
        #endif
        // How far away the surface is, and whether as many rays as one frame brings stand behind its light: few do where something
        // has just uncovered a narrow strip, and one that met a lamp would show again at each place that samples it
        return vec4(reflection.rgb, -abzaPackDistance(screenToViewDepth(data.depth), clamp(rays, 0.0, 1.0)));
    }
#endif

#ifdef ABZA_HAND_WIDE
    // The plane a surface lies in, for samples to come from it alone. dot(slope, vec3(texel + 0.5, 1)) times the distance along the
    // view of what a pixel shows is how far that lies along the plane's normal from the camera
    struct AbzaHandPlane {
        vec3 slope;
        float offset;
        float reach;
    };

    // geoNormal: the surface's, in view space; viewDistance: its distance along the view at texel
    AbzaHandPlane abzaHandPlane(ivec2 texel, vec3 geoNormal, float viewDistance) {
        vec2 slope = geoNormal.xy / vec2(gbufferProjection[0].x, gbufferProjection[1].y);
        AbzaHandPlane plane;
        plane.slope = vec3(slope * 2.0 * texelSize / screenEdge, dot(slope, gbufferProjection[2].xy - 1.0) - geoNormal.z);
        plane.offset = dot(plane.slope, vec3(vec2(texel) + 0.5, 1.0)) * viewDistance;
        plane.reach = 0.02 + 0.005 * viewDistance;
        return plane;
    }

    bool abzaOnHandPlane(AbzaHandPlane plane, ivec2 texel, float viewDistance) {
        return abs(dot(plane.slope, vec3(vec2(texel) + 0.5, 1.0)) * viewDistance - plane.offset) < plane.reach;
    }

    // Composite3: squares of 16 x 16 pixels, 4 x 4 side by side on rough surfaces, each row and column of them shifted by 4 pixels
    // against the next, on smoother ones 3 x 3 that overlap by half and weigh 1, 2, 1 each way. own: the pixel after Composite2
    vec3 abzaHandWide(ivec2 texel, vec4 own) {
        AbzaHandSurface surface = abzaHandSurface(texel);
        int width = abzaHandWidth(surface.smoothness);
        #ifdef ABZA_TEST_NO_WIDE
            // Test only (tools/gltest/HandTest.java): without this step
            width = 0;
        #endif
        if (width <= 16) {
            return own.rgb;
        }
        bool overlap = width < 64;
        int side = overlap ? 2 * REFLECTION_FILTER + 1 : 4 * REFLECTION_FILTER;
        // (the surface's distance, and how far its light can be trusted)
        vec2 origin = abzaUnpackDistance(-own.w);
        AbzaHandPlane plane = abzaHandPlane(texel, decodeNormal(texelFetch(colortex2, texel, 0).xy), origin.x);
        vec4 light = vec4(0.0);
        float most = 0.0;
        float found = 0.0;
        for (int i = 0; i < side; i++) {
            for (int j = 0; j < side; j++) {
                ivec2 place = ivec2(i, j) * 2 - side + 1;
                ivec2 sampleTexel = texel + (overlap ? place * 4 : place * 8 + place.yx * 2);
                if (any(lessThan(sampleTexel, ivec2(0))) || any(greaterThanEqual(sampleTexel, ivec2(screenSize * screenEdge)))) {
                    continue;
                }
                ivec2 tent = side + 1 - abs(place);
                float weight = overlap ? float(tent.x * tent.y) : 1.0;
                most += weight;
                vec4 sampleData = texelFetch(colortex4, sampleTexel, 0);
                if (sampleData.w < 0.0) {
                    vec2 sampled = abzaUnpackDistance(-sampleData.w);
                    weight *= float(abzaOnHandPlane(plane, sampleTexel, sampled.x)) * abzaHandWeight(surface, abzaHandSurface(sampleTexel));
                    found += weight;
                    light += vec4(sampleData.rgb, 1.0) * weight * sampled.y;
                }
            }
        }
        // The pixel's own square counts the more the fewer others there are, on narrow surfaces nearly alone
        if (most > 0.0) {
            float missing = max(most - found, 0.0) / most;
            light += vec4(own.rgb, 1.0) * most * missing * missing * missing * origin.y;
        }
        return light.w > 1e-4 ? light.rgb / light.w : own.rgb;
    }
#endif

#endif
