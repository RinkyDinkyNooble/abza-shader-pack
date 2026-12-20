//
//  ABZA Shader: water and modded liquids behind another translucent surface (glass in front of the sea). The translucent
//  gbuffer keeps the nearest translucent fragment only, so gbuffers_water also writes each liquid fragment's distance, sky
//  light and modded liquid slot (abza/liquids/Fluids.glsl, 0 for water) to colortex15, which other translucents leave
//  unchanged (alpha 0 with the blend mode in shaders.properties). Below 0 the distance is the other way round: how far the
//  water the camera is in reaches before a dry room (deferred98_a, abzaEyeWaterEnd; read by abza/liquids/EyeWater.glsl)
//

/*
const int colortex15Format = RGBA16F;
*/
const vec4 colortex15ClearColor = vec4(0.0, 0.0, 0.0, 0.0);

#ifdef ABZA_WATER_BEHIND_WRITE
    vec4 abzaWaterBehindData(vec3 viewPos, float skyLight, bool isLiquid, int liquidSlot) {
        return vec4(length(viewPos), skyLight, float(liquidSlot), float(isLiquid));
    }

    #include "/abza/lattice/Lattice.glsl"

    // A ray going from block to block of the lattice: the block it is in, the way to the next one on each axis, and the
    // distance at which the ray gets there, the one after that so much farther
    struct AbzaBlockSteps {
        ivec3 block;
        ivec3 way;
        vec3 next;
        vec3 apart;
    };

    // From pos (relative to the camera)
    AbzaBlockSteps abzaBlocksFrom(vec3 pos, vec3 worldDir) {
        vec3 start = pos + cameraPositionFract;
        vec3 corner = floor(start);
        vec3 up = vec3(greaterThanEqual(worldDir, vec3(0.0)));
        vec3 way = up * 2.0 - 1.0;
        vec3 apart = 1.0 / max(abs(worldDir), vec3(1e-6));
        return AbzaBlockSteps(ivec3(corner) + cameraPositionInt, ivec3(way), (corner + up - start) * way * apart, apart);
    }

    // Goes on to the next block; returns the distance at which the ray enters it
    float abzaNextBlock(inout AbzaBlockSteps steps) {
        float entered = min(steps.next.x, min(steps.next.y, steps.next.z));
        vec3 axis = abzaLatticeAxis(steps.next);
        steps.block += steps.way * ivec3(axis);
        steps.next += steps.apart * axis;
        return entered;
    }

    // Whether a ray that enters a block of glass or ice at pos (relative to the camera; normal: the face's, toward the
    // camera) leaves it into a dry place, by Shaders Companion's lattice: the first block on its way that isn't
    // see-through holds no water. False where the lattice doesn't know, and through more than 16 see-through blocks
    bool abzaDryBehind(vec3 pos, vec3 normal, vec3 worldDir) {
        if (!abzaLatticeStart()) {
            return false;
        }
        AbzaBlockSteps steps = abzaBlocksFrom(pos - normal * 0.01, worldDir);
        for (int i = 0; i <= 16; i++) {
            uint cell = abzaLatticeCell(steps.block);
            if (cell == 0u || (cell & ABZA_LATTICE_WATER) != 0u) {
                return false;
            }
            if (i > 0 && (cell & ABZA_LATTICE_SEE_THROUGH) == 0u) {
                return true;
            }
            abzaNextBlock(steps);
        }
        return false;
    }

    // Where the water the camera is in ends on a ray before the surface it meets, at so many blocks: the glass of a dry room,
    // which is drawn with the solid blocks. Its distance, or 0: the water goes on to that surface's own block, or the lattice
    // doesn't know, within 64 blocks on the way
    float abzaEyeWaterEnd(vec3 eye, vec3 worldDir, float blocks) {
        if (!abzaLatticeStart()) {
            return 0.0;
        }
        ivec3 last = ivec3(floor(eye + worldDir * (blocks - 0.02) + cameraPositionFract)) + cameraPositionInt;
        uint before = abzaLatticeCell(last);
        if (before == 0u || (before & ABZA_LATTICE_WATER) != 0u) {
            return 0.0;
        }
        AbzaBlockSteps steps = abzaBlocksFrom(eye, worldDir);
        float entered = 0.0;
        for (int i = 0; i < 64 && entered < blocks && steps.block != last; i++) {
            uint cell = abzaLatticeCell(steps.block);
            if (cell == 0u) {
                return 0.0;
            }
            if ((cell & ABZA_LATTICE_WATER) == 0u) {
                return entered;
            }
            entered = abzaNextBlock(steps);
        }
        return 0.0;
    }
#else
    #include "/abza/liquids/WaterSurface.glsl"
    #include "/abza/liquids/LiquidFog.glsl"
    #include "/abza/liquids/EyeWater.glsl"

    // Which liquid lies under the nearest liquid surface of this pixel, itself the nearest translucent one or behind it: water
    // or a modded liquid (LiquidFog.glsl's media)
    int abzaSurfaceLiquid(ivec2 texel) {
        #ifdef COMPANION_FLUIDS
            int slot = int(texelFetch(colortex15, texel, 0).b + 0.5);
            if (slot > 0) {
                return ABZA_MEDIUM_LIQUID + slot;
            }
        #endif
        return ABZA_MEDIUM_WATER;
    }

    // Distance from the camera to the liquid's surface behind this pixel's translucent surface (0 or less: none), and its sky light.
    // Far water: a translucent LOD surface in front of the solid LODs (where both depths agree, the LOD is land)
    float abzaWaterBehindDistance(ivec2 texel, vec2 coord, out float skyLight) {
        vec2 data = texelFetch(colortex15, texel, 0).rg;
        skyLight = data.g;
        #ifdef LOD
            if (data.r <= 0.0) {
                float lodDepth = getLodDepthWater(coord);
                if (lodDepth < 1.0 && lodDepth < getLodDepthSolid(coord)) {
                    skyLight = 1.0;
                    return length(screenToViewPosLod(coord, lodDepth));
                }
            }
        #endif
        return data.r;
    }

    // The fog of water or a modded liquid over the part of the path from the translucent surface to the solid one that
    // lies under its surface, and on water and what looks like it the sky its waves reflect, with water's Fresnel weight
    vec3 abzaWaterBehindFog(
        vec3 color, ivec2 texel, vec2 coord, vec3 worldDir, vec3 skyColor, float translucentDistance, float behindDistance
    ) {
        float skyLight;
        float waterDistance = abzaWaterBehindDistance(texel, coord, skyLight);
        float solidDistance = translucentDistance + behindDistance;
        // (a little behind it: a molten liquid's surface isn't behind itself)
        if (waterDistance > translucentDistance * 1.001 + 0.05 && waterDistance < solidDistance) {
            int medium = abzaSurfaceLiquid(texel);
            float weather = abzaWeatherAt(worldDir * waterDistance);
            color = abzaMediumFog(color, medium, worldDir, solidDistance - waterDistance, skyColor, skyLight, weather);
            #if defined SHADOW_AND_SKY && ABZA_AIR == 1
                if (worldDir.y < 0.0 && abzaLooksLikeWater(medium)) {
                    vec3 surfacePos = worldDir * waterDistance + gbufferModelViewInverse[3].xyz;
                    // The waves filtered for the water a pixel covers
                    float footprint = waterDistance * 2.0 / (gbufferProjection[1].y * screenSize.y * max(-worldDir.y, 0.05));
                    vec3 waveNormal = abzaWaterSurfaceNormal(surfacePos, worldDir, footprint);
                    color = abzaSkyReflection(color, surfacePos, worldDir, waveNormal, 0.02, skyLight, skyColor);
                }
            #endif
        }
        return color;
    }
#endif
