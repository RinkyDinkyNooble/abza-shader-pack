//
//  ABZA Shader: the shade of mobs, vehicles and other entities on themselves and on the ground around them, where the
//  lattice gives the ambient occlusion (abza/lattice/LatticeAO.glsl). The lattice holds blocks only, so near an entity on
//  screen a visibility bitmask trace runs for what it hits of entities alone, and the light they take comes off what the
//  lattice leaves.
//
//  Deferred0 (with ABZA_ENTITY_SHADE_TRACE defined) traces one slice a pixel and hands it on (colortex10, b) beside what the
//  frames before kept of the shade (g). Deferred12 takes the mean of the slices of the 5 x 5 pixels around on the same
//  surface, over which they look evenly spread ways, holds what is kept to that mean, blends the two, shades with the
//  result and keeps it for the next frame.
//
//  Without FIX_SHADE_TRAIL Deferred0 blends the slice into what is kept, and Deferred12 smooths that: over 5 x 5 pixels in a
//  surface's first frames, after them over 3 x 3, where the slices are almost evenly spread.
//

#ifdef FIX_MOB_SHADE
    #ifdef ABZA_LATTICE_AO
        #define ABZA_ENTITY_SHADE
    #endif
#endif

#ifdef ABZA_ENTITY_SHADE
    // Blocks from an entity its shade reaches
    #define ABZA_ENTITY_SHADE_REACH 2.0
    // Frames its shade is averaged over at most: fewer than the rest of the ambient occlusion, so it follows a moving entity
    #define ABZA_ENTITY_SHADE_FRAMES 7.0
    // The least shade kept near an entity: 0 marks pixels without one near, which have nothing to smooth
    #define ABZA_ENTITY_SHADE_LEAST 1e-4
    #ifdef FIX_SHADE_TRAIL
        // What is kept is held to the mean of this frame's slices around the pixel before the two are blended: within this
        // much of the mean and this share of it
        #define ABZA_ENTITY_SHADE_HOLD
        #define ABZA_ENTITY_SHADE_HOLD_LEAST 0.02
        #define ABZA_ENTITY_SHADE_HOLD_SHARE 0.15
    #endif
#endif

#if defined ABZA_ENTITY_SHADE && defined ABZA_ENTITY_SHADE_TRACE
    // For abzaEntitiesNear: the mean of an area of colortex11
    const bool colortex11MipmapEnabled = true;

    // Blocks an entity is taken to be thick behind what the screen shows of it
    #define ABZA_ENTITY_THICKNESS 1.0
    // Samples along a slice, each farther than the one before by the same factor, and the first one's share of the reach
    #define ABZA_ENTITY_SHADE_STEPS 12
    #define ABZA_ENTITY_SHADE_START 0.01

    #include "/abza/lighting/AOTrace.glsl"

    // Whether an entity lies within a number of pixels of this one
    bool abzaEntitiesNear(float pixels) {
        float lod = log2(max(pixels, 1.0));
        vec2 entity = vec2(0.0);
        for (int i = 0; i < 4; i++) {
            entity += textureLod(colortex11, (gl_FragCoord.xy + (vec2(i & 1, i >> 1) - 0.5) * pixels) * texelSize, lod).xy;
        }
        return entity.x + entity.y > 0.0;
    }

    // Where a pixel's slice looks (x) and where between two steps its samples lie (y), 0 to 1: 25 evenly spread pairs over any
    // 5 x 5 pixels, nine almost evenly spread ones over any 3 x 3, moved on each frame
    vec2 abzaEntityShadeNoise() {
        ivec2 texel = ivec2(gl_FragCoord.xy);
        return fract(float((5 * texel.x + 8 * texel.y) % 25) * vec2(1.0 / 25.0, 7.0 / 25.0) + float(frameCounter & 1023) * vec2(0.7548776662, 0.5698402910) + 0.5);
    }

    // The share of the light entities hide from a surface, 0 to 1, in one slice that reaches a number of pixels
    float abzaTraceEntities(vec3 originViewPos, vec3 normal, float pixels) {
        vec2 noise = abzaEntityShadeNoise();
        vec3 viewDir = -normalize(originViewPos);
        vec4 Q_toV = GetQuaternion(viewDir);
        vec3 normalVVS = Transform_Qz0(normal, Q_toV * vec4(vec3(-1.0), 1.0));
        vec3 rayDir = Transform_Vz0Qz0(SamplePartialSliceDir(normalVVS, noise.x), Q_toV);

        // The slice on screen
        vec3 projectionScale = vec3(gbufferProjection[0].x, gbufferProjection[1].y, gbufferProjection[2].z);
        vec4 originProjPos = vec4(projectionScale * originViewPos + gbufferProjection[3].xyz, -originViewPos.z);
        #ifdef TAA
            originProjPos.xy += taaOffset * originProjPos.w;
        #endif
        vec4 projDirection = vec4(projectionScale * rayDir, -rayDir.z);
        projDirection.xy += gbufferProjection[2].xy * rayDir.z;
        vec4 targetProjPos = originProjPos + projDirection * projIntersectionScreenEdge(originProjPos, projDirection);
        vec2 originCoord = originProjPos.xy * (0.5 / originProjPos.w) + 0.5;
        vec2 targetCoord = targetProjPos.xy * (0.5 / targetProjPos.w) + 0.5;
        #if SR_ENABLE
            originCoord *= renderScale;
            targetCoord *= renderScale;
        #endif
        vec2 sampleRange = (targetCoord - originCoord) * screenSize;
        float rangeInv = inversesqrt(dot(sampleRange, sampleRange));
        vec2 stepDir = sampleRange * rangeInv * texelSize;

        // The slice's sectors, mapped as in screenSpaceVisibiliyBitmask (Deferred12)
        vec3 sliceN = cross(viewDir, rayDir);
        vec3 projN = normal - sliceN * dot(normal, sliceN);
        float projNSqrLen = dot(projN, projN);
        if (projNSqrLen == 0.0) {
            return 0.0;
        }
        float cosN = dot(projN, viewDir) * inversesqrt(projNSqrLen);
        float angN = signMul(ACos(cosN), dot(viewDir, cross(sliceN, projN)));
        float sinN = sin(angN);
        float w0 = clamp((sinN / (cosN + angN * sinN)) * (PI / 4.0) + 0.5, 0.0, 1.0);
        float t1 = 0.25 / (cosN + angN * sinN);
        float remapMul = 32.0 / (1.0 - w0);
        float remapAdd = -w0 * remapMul + 64.0 + remapMul * (3.0 * cosN + (4.0 * angN + PI) * sinN) * t1;
        remapMul *= t1;

        float start = max(pixels * ABZA_ENTITY_SHADE_START, 1.0);
        float stepScale = log2(clamp(start * rangeInv, start / pixels, 1.0)) / -float(ABZA_ENTITY_SHADE_STEPS);
        float stepSize = start * exp2(stepScale * noise.y);
        stepScale = exp2(stepScale);
        // The sectors entities cover
        uint entityBits = 0u;
        float shade = 0.0;
        for (int i = 0; i < ABZA_ENTITY_SHADE_STEPS; i++) {
            vec2 sampleCoord = originCoord + stepDir * stepSize;
            stepSize *= stepScale;
            if (any(greaterThan(floatBitsToUint(sampleCoord), floatBitsToUint(screenEdge)))) {
                break;
            }
            ivec2 sampleTexel = ivec2(sampleCoord * screenSize);
            if (texelFetch(colortex11, sampleTexel, 0).z == 0.0) {
                continue;
            }
            float sampleDepth = texelFetch(depthtex1, sampleTexel, 0).r;
            // The hand, drawn into depths around 0.5, leaves what colortex11 holds of an entity behind it
            if (sampleDepth < 0.5 + 0.5 * MC_HAND_DEPTH) {
                continue;
            }
            vec3 sampleViewPos = screenToViewPos(sampleCoord, sampleDepth);
            vec3 deltaPosFront = sampleViewPos - originViewPos;
            float weight = abzaOccluderWeight(deltaPosFront, ABZA_ENTITY_SHADE_REACH);
            if (weight > 0.0) {
                vec3 deltaPosBack = deltaPosFront + normalize(sampleViewPos) * ABZA_ENTITY_THICKNESS;
                uint bits = abzaOccluderBits(deltaPosFront, deltaPosBack, viewDir, angN, sinN, remapMul, remapAdd);
                shade += float(CountBits(bits & ~entityBits)) * weight;
                entityBits |= bits;
            }
        }
        return shade / 32.0;
    }

    // This frame's slice alone, after abzaEntityShadeKept
    float abzaEntityShadeNow = 0.0;

    // What is kept of the light entities take from a surface: handed on as it is with ABZA_ENTITY_SHADE_HOLD, else blended
    // with this frame's slice by the number of frames it holds
    float abzaEntityShadeKept(vec3 viewPos, vec3 geoNormal, float kept, float keptFrames) {
        // (colortex11's smallest copy: whether there is an entity on screen)
        if (kept == 0.0 && dot(textureLod(colortex11, vec2(0.5), 12.0).xy, vec2(1.0)) == 0.0) {
            return 0.0;
        }
        // The lattice answers within 23 blocks of the camera
        float pixels = ABZA_ENTITY_SHADE_REACH * 0.5 * gbufferProjection[1].y * screenSize.y / -viewPos.z;
        bool traces = all(lessThan(abs(viewToWorldPos(viewPos)), vec3(23.0))) && abzaLatticeStart() && abzaLatticeFieldStart() && abzaEntitiesNear(pixels);
        float shade = traces ? abzaTraceEntities(viewPos + geoNormal * 3e-3, geoNormal, pixels) : 0.0;
        // (false for NaN too)
        abzaEntityShadeNow = shade > 0.0 ? min(shade, 1.0) : 0.0;
        #ifdef ABZA_ENTITY_SHADE_HOLD
            shade = kept;
        #else
            shade = mix(kept, shade, 1.0 / min(keptFrames + 1.0, ABZA_ENTITY_SHADE_FRAMES));
        #endif
        float least = traces ? ABZA_ENTITY_SHADE_LEAST : 0.0;
        // (false for NaN too)
        return shade > ABZA_ENTITY_SHADE_LEAST ? min(shade, 1.0) : least;
    }
#elif defined ABZA_ENTITY_SHADE
    // Up to how many frames a pixel's shade is smoothed over 5 x 5 pixels, after that over 3 x 3; with
    // ABZA_ENTITY_SHADE_HOLD always over 5 x 5
    #define ABZA_ENTITY_SHADE_FRESH 4.0
    // colortex10's channel that is smoothed between pixels: this frame's slices, else what is kept with them blended in
    #ifdef ABZA_ENTITY_SHADE_HOLD
        #define ABZA_ENTITY_SHADE_SMOOTHED b
    #else
        #define ABZA_ENTITY_SHADE_SMOOTHED g
    #endif
    // Blocks away from the camera or toward it a neighbour may lie at most: far away a pixel covers more ground than the shade
    // at an entity's feet does
    #define ABZA_ENTITY_SHADE_SPREAD 0.05

    // The plane a pixel lies on, in 1 / view depth, which changes evenly over it on screen: the pixel's, the change a pixel to
    // the right and up, how far off a neighbour on the plane may be, and the largest change within ABZA_ENTITY_SHADE_SPREAD
    struct AbzaShadePlane {
        float depthInv;
        vec2 slope;
        float tolerance;
        float steepest;
    };

    // A pixel's 1 / view depth; 0 on the selection outline (the depth's lowest bit, Deferred0)
    float abzaShadeDepthInv(ivec2 texel) {
        uint depthBits = texelFetch(colortex6, texel, 0).r;
        float depthInv = (uintBitsToFloat(depthBits) * 2.0 - 1.0) * gbufferProjectionInverse[2].w + gbufferProjectionInverse[3].w;
        return (depthBits & 1u) == 0u ? depthInv : 0.0;
    }

    AbzaShadePlane abzaShadePlane(ivec2 texel, vec3 viewPos, vec3 geoNormal, float parallaxOffset) {
        AbzaShadePlane plane;
        plane.depthInv = abzaShadeDepthInv(texel);
        // A pixel's size at a depth of 1
        vec2 pixel = 2.0 * texelSize * vec2(gbufferProjectionInverse[0].x, gbufferProjectionInverse[1].y);
        #if SR_ENABLE
            pixel *= upscaleRatio;
        #endif
        float planeInv = 1.0 / max(abs(dot(geoNormal, viewPos)), 1e-3);
        plane.slope = -geoNormal.xy * pixel * planeInv;
        // Half a pixel, and the depth of a texture's relief
        plane.tolerance = (0.5 * pixel.y + parallaxOffset * PARALLAX_DEPTH * 0.2 * plane.depthInv) * planeInv;
        plane.steepest = ABZA_ENTITY_SHADE_SPREAD * plane.depthInv * plane.depthInv;
        return plane;
    }

    // A neighbour's shade (x) and whether it lies on the plane (y); 0 where it doesn't
    vec2 abzaShadeNeighbour(AbzaShadePlane plane, ivec2 texel, ivec2 offset) {
        float change = dot(plane.slope, vec2(offset));
        float onPlane = float(abs(abzaShadeDepthInv(texel + offset) - plane.depthInv - change) < plane.tolerance && abs(change) < plane.steepest);
        return vec2(texelFetch(colortex10, texel + offset, 0).ABZA_ENTITY_SHADE_SMOOTHED, 1.0) * onPlane;
    }

    // The light entities take from a surface, smoothed over the pixels around it on its plane. frames: how many are in its
    // history, this one included. With ABZA_ENTITY_SHADE_HOLD the mean of this frame's slices, blended with what the pixel
    // has kept, which is held to that mean
    float abzaEntityShadeSmooth(ivec2 texel, vec3 viewPos, vec3 geoNormal, float parallaxOffset, float frames) {
        vec2 own = texelFetch(colortex10, texel, 0).gb;
        float kept = own.x;
        #ifdef ABZA_ENTITY_SHADE_HOLD
            vec2 sum = vec2(own.y, 1.0);
            const bool wide = true;
        #else
            vec2 sum = vec2(kept, 1.0);
            bool wide = frames < ABZA_ENTITY_SHADE_FRESH + 0.5;
        #endif
        if (kept > 0.0) {
            AbzaShadePlane plane = abzaShadePlane(texel, viewPos, geoNormal, parallaxOffset);
            // The 8 pixels around it, a side of two steps after the other, and the 16 around those
            ivec2 offset = ivec2(-1);
            ivec2 side = ivec2(1, 0);
            for (int i = 0; i < 8; i++) {
                sum += abzaShadeNeighbour(plane, texel, offset);
                offset += side;
                side = (i & 1) == 1 ? ivec2(-side.y, side.x) : side;
            }
            if (wide) {
                offset = ivec2(-2);
                for (int i = 0; i < 16; i++) {
                    sum += abzaShadeNeighbour(plane, texel, offset);
                    offset += side;
                    side = (i & 3) == 3 ? ivec2(-side.y, side.x) : side;
                }
            }
        }
        float shade = sum.x / sum.y;
        #ifdef ABZA_ENTITY_SHADE_HOLD
            float reach = ABZA_ENTITY_SHADE_HOLD_LEAST + ABZA_ENTITY_SHADE_HOLD_SHARE * shade;
            shade = mix(clamp(kept, shade - reach, shade + reach), shade, 1.0 / min(frames, ABZA_ENTITY_SHADE_FRAMES));
        #endif
        return shade;
    }

    // Adds the share of the light entities take (0 to 1) to the lattice's occlusion, and to its crease occlusion by the
    // lattice's own rule
    void abzaAddEntityShade(float shade, inout float occlusion, inout float crease) {
        occlusion = 1.0 - (1.0 - occlusion) * (1.0 - shade);
        crease = 1.0 - (1.0 - crease) * (1.0 - abzaLatticeCrease(1.0 - shade, 0.0));
    }
#endif
