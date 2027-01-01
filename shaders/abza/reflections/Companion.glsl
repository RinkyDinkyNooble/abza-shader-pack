//
//  ABZA Shader: reflections from Shaders Companion, a companion mod that draws a low-resolution cube view of the
//  terrain, entities and its far terrain around the camera, and a mirror view, into textures (layout: the mod's
//  API.md). The views' far terrain fills the same fields as chunk blocks.
//

#ifndef ABZA_COMPANION_GLSL
#define ABZA_COMPANION_GLSL

#ifdef COMPANION_REFLECTIONS
    #define ABZA_COMPANION
#endif
#ifdef COMPANION_REFLECTED_WATER
    // Water in the mod's views shaded as water, glass as glass
    #define ABZA_COMPANION_WATER
#endif
#ifdef COMPANION_MIRROR
    #define ABZA_MIRROR
    // Planes Shaders Companion mirrors at most (shaders.properties asks the mod for as many)
    #define ABZA_MIRROR_PLANES COMPANION_MIRROR_PLANES
    #ifdef COMPANION_MIRROR_LIGHTING
        // The mirror view lit by deferred14 (abza/reflections/MirrorLightPass.frag) into colortex14
        #define ABZA_MIRROR_LIGHTING
        #ifdef COMPANION_REFLECTED_WATER
            // deferred14 reads the mod's copy of the surfaces behind the mirror view's water and glass
            #define ABZA_MIRROR_BEHIND
        #endif
    #endif
#endif

#if defined ABZA_COMPANION || defined ABZA_MIRROR
    #include "/abza/CompanionLink.glsl"
    #include "/abza/reflections/SurfaceLight.glsl"
    #include "/abza/liquids/RainCover.glsl"
    // Blocks with a material class in the mod's views lit with their class's values
    #include "/abza/reflections/ViewMaterial.glsl"
    // Steady ambient occlusion for surfaces found off screen, as Deferred12 shades them on screen
    #include "/abza/lattice/LatticeAO.glsl"

    #ifdef ABZA_COMPANION_WATER
        #include "/abza/liquids/WaterSurface.glsl"
    #endif

    // The view texels' decode and the rules the screen gives their surfaces
    #include "/abza/reflections/ViewTexel.glsl"

    // The lit colour of a surface the mod drew, from its albedo (alpha below 1 on water and glass) and data texels (the
    // cube's or the mirror view's; abza/reflections/ViewTexel.glsl); surfacePos is the surface point, relative to this
    // frame's camera, and rayDir the direction the reflection ray reached it in. Opaque blocks with a material class are
    // lit with their class's values (abza/reflections/ViewMaterial.glsl). pane: a pane of glass, of which only its own light
    // is wanted, as abza/reflections/MirrorLightPass.frag lays it over what lies behind: its colour by its alpha, and the sky
    // it reflects.
    vec3 abzaCompanionShadeTexel(vec4 albedoTexel, vec4 rawData, vec3 surfacePos, vec3 rayDir, bool pane) {
        vec3 albedo = albedoTexel.rgb;
        AbzaViewTexel texel = abzaViewTexel(rawData, surfacePos, rayDir);
        vec3 light = vec3(0.0);
        #ifdef ABZA_COMPANION_WATER
            bool water = abzaCompanionIsWater(texel.id);
            if (water) {
                // Deep water, as nothing under it is in this layer: its colour and the sky it reflects
                light = waterFogTotal(vec3(0.0), rayDir, skyColorUp, 64.0, texel.skyLevel, abzaWeatherAt(surfacePos));
            } else
        #endif
        {
            // Plants and leaves let sunlight through
            float translucent = float(abzaTerrainPorosity(abzaViewTexelMaterial(texel)) > 64.5 / 255.0);
            float emissive = abzaViewTexelEmission(texel, albedo, surfacePos);
            vec3 linearAlbedo = pow(albedo, vec3(2.2));
            float ambientShade;
            float directShade;
            abzaLatticeShade(surfacePos, texel.normal, ambientShade, directShade);
            #ifdef COMPANION_MATERIALS
                // Opaque surfaces only: water and glass (alpha below 1) keep their own look
                AbzaMaterial material;
                if (albedoTexel.a > 0.999 && abzaViewMaterial(abzaViewTexelClass(texel.id), linearAlbedo, material)) {
                    light = abzaViewClassedLight(material, linearAlbedo, texel.normal, rayDir, surfacePos, texel.blockLevel, texel.skyLevel, texel.groundPlant, ambientShade, directShade) +
                        linearAlbedo * emissive * PBR_BRIGHTNESS * PI;
                    #ifdef ABZA_LAMPS
                        abzaCountLamps(light);
                    #endif
                    return light;
                }
            #endif
            light = abzaSurfaceLight(texel.blockLevel, texel.skyLevel, surfacePos, texel.normal, translucent, texel.groundPlant, ambientShade, directShade) +
                emissive * PBR_BRIGHTNESS * PI;
            #ifdef ABZA_LAMPS
                abzaCountLamps(light);
            #endif
            light = linearAlbedo * light * (pane ? albedoTexel.a : 1.0);
        }
        #ifdef ABZA_COMPANION_WATER
            if (water || pane) {
                light = abzaSkyReflection(light, surfacePos, rayDir, texel.normal, water ? 0.02 : 0.04, texel.skyLevel, skyColorUp);
            }
        #endif
        return light;
    }
#endif

#ifdef ABZA_COMPANION
    // Bound by resource location in shaders.properties; without the mod Oculus binds Minecraft's missing texture
    uniform sampler2D scAlbedo;
    uniform sampler2D scData;
    uniform sampler2D scDistance;
    uniform sampler2D scInfo;

    #define ABZA_COMPANION_STEPS 40
    // Halvings of the step a hit lies in: for mirrors, and for surfaces that blur what they reflect
    #define ABZA_COMPANION_REFINEMENTS 6
    #define ABZA_COMPANION_BLURRED_REFINEMENTS 4
    // Surfaces closer than this (blocks) to the reflecting surface's own plane are not hits: the surface itself, what
    // lies level with it, and far water, a voxel high: 1/9 block above the water it continues
    #define ABZA_COMPANION_PLANE_MARGIN 0.2

    // True when the mod is installed, speaks this protocol and has drawn the cube at least once
    bool abzaCompanionLinked() {
        vec4 header = texelFetch(scInfo, ivec2(0, 0), 0);
        return abzaLinked(header.xy, ABZA_SC_MAGIC, ABZA_SC_CUBE_PROTOCOL) && header.z > 0.0;
    }

    // Faces: 0 +x, 1 -x, 2 +y, 3 -y, 4 +z, 5 -z, by the direction's largest component
    int abzaCompanionFace(vec3 d) {
        vec3 a = abs(d);
        if (a.x >= a.y && a.x >= a.z) return d.x >= 0.0 ? 0 : 1;
        if (a.y >= a.z) return d.y >= 0.0 ? 2 : 3;
        return d.z >= 0.0 ? 4 : 5;
    }

    // Atlas coordinate of direction d on a face. Each face is a 90 degree view with its own up and right axes; the
    // atlas holds 3 x 2 faces, face i at column i % 3 and row i / 3 (row 0 at the bottom)
    vec2 abzaCompanionCoord(vec3 d, int face, float faceSize) {
        // (by selection: branches here, or the column and row by division, cost a tenth of the rays' time)
        float side = (face & 1) == 0 ? 1.0 : -1.0;
        vec3 rightUpForward = face < 2 ? vec3(side * d.z, d.y, side * d.x) : face < 4 ? vec3(d.x, side * d.z, side * d.y) : vec3(-side * d.x, d.y, side * d.z);
        vec2 uv = 0.5 + 0.5 * rightUpForward.xy / rightUpForward.z;
        uv = clamp(uv, vec2(0.5 / faceSize), vec2(1.0 - 0.5 / faceSize));
        return (vec2(float(face < 3 ? face : face - 3), face < 3 ? 0.0 : 1.0) + uv) / vec2(3.0, 2.0);
    }

    // The face whose origin a ray's last lookup used (-1 before the first) and that origin, so that the next point, mostly on the
    // same face, doesn't read it again
    struct AbzaCompanionOrigin {
        int face;
        vec4 origin;
    };
    #define ABZA_COMPANION_NO_ORIGIN AbzaCompanionOrigin(-1, vec4(0.0))

    // Where a point relative to this frame's camera lies in the cube. Each face was drawn from where the camera was then,
    // so the point is looked up from its face's origin. Returns false where that face hasn't been drawn yet.
    bool abzaCompanionLookup(vec3 p, float faceSize, inout AbzaCompanionOrigin held, out vec3 fromOrigin, out vec2 coord) {
        int face = abzaCompanionFace(p);
        if (face != held.face) {
            held.origin = texelFetch(scInfo, ivec2(1 + face, 0), 0);
        }
        fromOrigin = p - held.origin.xyz;
        held.face = abzaCompanionFace(fromOrigin);
        if (held.face != face) {
            held.origin = texelFetch(scInfo, ivec2(1 + held.face, 0), 0);
            fromOrigin = p - held.origin.xyz;
        }
        coord = abzaCompanionCoord(fromOrigin, held.face, faceSize);
        return held.origin.w >= 0.0;
    }

    // The lit colour of the cube's surface at an atlas coordinate; surfacePos is the surface point, relative to this
    // frame's camera, reached by a ray in direction rayDir. pane: of a pane of glass only its own light
    vec3 abzaCompanionShade(vec2 coord, vec3 surfacePos, vec3 rayDir, bool pane) {
        return abzaCompanionShadeTexel(textureLod(scAlbedo, coord, 0.0), textureLod(scData, coord, 0.0), surfacePos, rayDir, pane);
    }

    // The normal of the cube's surface at an atlas coordinate, in world space
    vec3 abzaCompanionNormal(vec2 coord) {
        return normalize(abzaDataNormal(uint(round(textureLod(scData, coord, 0.0).r * 65535.0))));
    }

    #ifdef ABZA_COMPANION_WATER
        // Whether the cube shows a pane of glass at an atlas coordinate, reached by a ray in direction rayDir; what it lets
        // through of the light behind it, less what it reflects
        bool abzaCompanionPane(vec2 coord, vec3 rayDir, out vec3 through) {
            vec4 albedo = textureLod(scAlbedo, coord, 0.0);
            through = abzaGlassStain(pow(albedo.rgb, vec3(2.2)), albedo.a) *
                (1.0 - fresnel(abs(dot(abzaCompanionNormal(coord), rayDir)), vec3(0.04)).x);
            return albedo.a < 0.999 && !abzaCompanionIsWater(uint(round(textureLod(scData, coord, 0.0).b * 65535.0)));
        }
    #endif

    // The point on the cube's surface seen along fromOrigin (a lookup's direction from its face's origin), relative to
    // this frame's camera, for a lookup made at point p
    vec3 abzaCompanionSurfacePoint(vec3 p, vec3 fromOrigin, float surface) {
        return p - fromOrigin + normalize(fromOrigin) * surface;
    }

    // Where the cube shows a surface at a point relative to this frame's camera (within a quarter block, plus 3% of the
    // distance for the texels' steps on surfaces seen at a grazing angle): its atlas coordinate and surface point; false
    // where the point is hidden from the cube or not drawn
    bool abzaCompanionSurfaceAt(vec3 p, out vec2 coord, out vec3 surfacePos) {
        surfacePos = p;
        float faceSize = texelFetch(scInfo, ivec2(0, 0), 0).z;
        AbzaCompanionOrigin held = ABZA_COMPANION_NO_ORIGIN;
        vec3 fromOrigin;
        if (!abzaCompanionLookup(p, faceSize, held, fromOrigin, coord)) {
            return false;
        }
        float surface = textureLod(scDistance, coord, 0.0).r;
        if (surface <= 0.0 || abs(length(fromOrigin) - surface) > 0.25 + 0.03 * surface) {
            return false;
        }
        surfacePos = abzaCompanionSurfacePoint(p, fromOrigin, surface);
        return true;
    }

    // Traces a ray from a point relative to the camera through the cube's distance map, in steps that grow with
    // distance, like screen-space reflection on a screen all around the camera. A sample is behind the cube's surface
    // when it is farther from the face's origin than the surface in its direction; a crossing within the step's length
    // is refined by halving and is a hit when the refined point lies on the surface, clear of the reflecting surface's
    // plane (planeNormal through worldPos). Past the march, far surfaces (distant terrain, the mod's far terrain) are
    // read in the ray's direction and count where they lie past the marched part of the ray. startDistance: the march
    // starts there, with the steps it would have by then (the ray is known to be free so far). refinements: the halvings
    // at a hit. mirrors: the ray comes from glass or water, for which what rises from its plane counts within that margin too.
    // Returns 1 on a hit (its atlas coordinate, its surface point relative to this frame's camera, and the distance travelled; abzaCompanionShade
    // lights it), 0 when the cube sees open sky in the ray's way, -1 where part of the cube hasn't been drawn yet or the
    // ray's way is unknown.
    int abzaCompanionTrace(vec3 worldPos, vec3 worldDir, vec3 planeNormal, float startDistance, int refinements, bool mirrors, out vec2 hitCoord, out vec3 hitPos, out float hitDistance) {
        hitCoord = vec2(0.0);
        hitPos = worldPos;
        hitDistance = 0.0;
        float faceSize = texelFetch(scInfo, ivec2(0, 0), 0).z;
        float range = texelFetch(scInfo, ivec2(7, 0), 0).z;
        float stepLength = 0.15 + 0.12 * startDistance;
        float t = 0.05 + startDistance;
        float previousT = startDistance;
        bool previousInFront = true;
        AbzaCompanionOrigin held = ABZA_COMPANION_NO_ORIGIN;
        vec3 fromOrigin;
        vec2 coord;
        float surface;
        // Steps grow by 1.12: the ones the start leaves out
        int i = int(8.824 * log(1.0 + 0.8 * startDistance));
        // March to a crossing, refine it, march on where it was none. The refining stands behind the march's loop: rays that the
        // GPU works on together cross after different numbers of steps, and inside the loop each would refine while the others wait
        while (i < ABZA_COMPANION_STEPS) {
            vec3 p;
            bool crossing = false;
            while (i < ABZA_COMPANION_STEPS) {
                p = worldPos + worldDir * t;
                if (!abzaCompanionLookup(p, faceSize, held, fromOrigin, coord)) {
                    return -1;
                }
                surface = textureLod(scDistance, coord, 0.0).r;
                float behind = length(fromOrigin) - surface;
                // A crossing: behind the surface by less than a step, or by any amount after a sample in front of it (a
                // surface seen at a grazing angle from the origin, such as a far floor or ceiling, lies far behind a sample
                // just past it along the line of sight)
                crossing = surface > 0.0 && behind > 0.0 && (previousInFront || behind < stepLength * 1.5 + 0.02 * surface);
                if (crossing || length(p.xz) > range) {
                    break;
                }
                previousInFront = surface <= 0.0 || behind <= 0.0;
                previousT = t;
                t += stepLength;
                stepLength *= 1.12;
                i++;
            }
            if (!crossing) {
                break;
            }
            // Halve the step. fromOrigin, coord and surface stay those of the nearest point behind the surface
            float frontT = previousT;
            float backT = t;
            vec3 backPoint = p;
            for (int j = 0; j < refinements; j++) {
                float middle = (frontT + backT) * 0.5;
                vec3 middlePoint = worldPos + worldDir * middle;
                vec3 middleFromOrigin;
                vec2 middleCoord;
                abzaCompanionLookup(middlePoint, faceSize, held, middleFromOrigin, middleCoord);
                float middleSurface = textureLod(scDistance, middleCoord, 0.0).r;
                if (middleSurface > 0.0 && length(middleFromOrigin) > middleSurface) {
                    backT = middle;
                    backPoint = middlePoint;
                    fromOrigin = middleFromOrigin;
                    coord = middleCoord;
                    surface = middleSurface;
                } else {
                    frontT = middle;
                }
            }
            // A real crossing refines onto the surface. Passing behind an object's silhouette (seen from the
            // origin) refines onto the edge instead, where the surface jumps: no hit, keep tracing.
            if (abs(length(fromOrigin) - surface) < stepLength * 0.25 + 0.1 + 0.01 * surface) {
                vec3 surfacePos = abzaCompanionSurfacePoint(backPoint, fromOrigin, surface);
                float height = dot(surfacePos - worldPos, planeNormal);
                // (what rises from the plane: not what lies along it, nor the sides of far water)
                if (height > ABZA_COMPANION_PLANE_MARGIN ||
                    mirrors && height > -0.05 && abs(dot(abzaCompanionNormal(coord), planeNormal)) < 0.5 && !abzaViewFar(surfacePos)) {
                    hitCoord = coord;
                    hitPos = surfacePos;
                    hitDistance = backT;
                    return 1;
                }
            }
            if (length(p.xz) > range) {
                break;
            }
            previousInFront = false;
            previousT = t;
            t += stepLength;
            stepLength *= 1.12;
            i++;
        }
        // Surfaces beyond the march, read in the ray's direction from the faces' origins: a hit only past the part of
        // the ray already marched, measured along the ray from its start
        vec3 farPoint = worldDir * 65536.0;
        if (!abzaCompanionLookup(farPoint, faceSize, held, fromOrigin, coord)) {
            return -1;
        }
        surface = textureLod(scDistance, coord, 0.0).r;
        vec3 surfacePos = abzaCompanionSurfacePoint(farPoint, fromOrigin, surface);
        if (surface > 0.0 && dot(surfacePos - worldPos, worldDir) > t) {
            if (dot(surfacePos - worldPos, planeNormal) > ABZA_COMPANION_PLANE_MARGIN) {
                hitCoord = coord;
                hitPos = surfacePos;
                hitDistance = distance(worldPos, surfacePos);
                return 1;
            }
        }
        // Open sky only where the cube sees sky in the ray's direction. A surface there that the march passed without
        // a hit (a wall or ceiling crossed at a grazing angle, between two steps) means the ray's way is unknown: taken
        // for open sky it would light reflections indoors with full daylight, in patches that change from frame to frame.
        return surface > 0.0 ? -1 : 0;
    }
#endif

#endif
