//
//  ABZA Shader: reflections from Shaders Companion, a companion mod that draws a low-resolution cube view of the
//  terrain, entities and its far terrain around the camera, and a mirror view, into textures (layout: the mod's API.md,
//  cube protocol 2, mirror view protocol 3). The views' far terrain fills the same fields as chunk blocks.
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
    #define ABZA_MIRROR_PROTOCOL 3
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
    #include "/abza/reflections/SurfaceLight.glsl"
    #include "/abza/liquids/RainCover.glsl"
    // Blocks with a material class in the mod's views lit with their class's values
    #include "/abza/reflections/ViewMaterial.glsl"
    // Steady ambient occlusion for surfaces found off screen, as Deferred12 shades them on screen
    #include "/abza/lattice/LatticeAO.glsl"

    // What steady ambient occlusion leaves of a surface's ambient and direct light (abzaSurfaceLight's factors), for a
    // surface point relative to the camera with a world-space normal: the lattice's occlusion and crease where it
    // covers (no contact shade, see abzaLatticeOcclusionAt), 1 elsewhere or with the option off
    void abzaLatticeShade(vec3 pos, vec3 normal, out float ambientShade, out float directShade) {
        ambientShade = 1.0;
        directShade = 1.0;
        #ifdef ABZA_LATTICE_AO
            float occlusion;
            float crease;
            float share = abzaLatticeOcclusionAt(pos, normal, false, occlusion, crease);
            ambientShade = (1.0 - occlusion * share) * abzaCreaseLight(crease * share, 1.0);
            directShade = abzaCreaseLight(crease * share, CREASE_SHADING_DIRECT);
        #endif
    }
    #ifdef ABZA_COMPANION_WATER
        #include "/abza/liquids/WaterSurface.glsl"
    #endif

    // The view texels' decode and the rules the screen gives their surfaces
    #include "/abza/reflections/ViewTexel.glsl"

    // The lit colour of a surface the mod drew, from its albedo (alpha below 1 on water and glass) and data texels (the
    // cube's or the mirror view's; abza/reflections/ViewTexel.glsl); surfacePos is the surface point, relative to this
    // frame's camera, and rayDir the direction the reflection ray reached it in. Opaque blocks with a material class are
    // lit with their class's values (abza/reflections/ViewMaterial.glsl).
    vec3 abzaCompanionShadeTexel(vec4 albedoTexel, vec4 rawData, vec3 surfacePos, vec3 rayDir) {
        vec3 albedo = albedoTexel.rgb;
        AbzaViewTexel texel = abzaViewTexel(rawData, surfacePos, rayDir);
        #ifdef ABZA_COMPANION_WATER
            if (abzaCompanionIsWater(texel.id)) {
                // Deep water, as nothing under it is in this layer: its colour and the sky it reflects
                vec3 deepWater = waterFogTotal(vec3(0.0), rayDir, skyColorUp, 64.0, texel.skyLevel);
                return abzaSkyReflection(deepWater, surfacePos, rayDir, texel.normal, 0.02, texel.skyLevel, skyColorUp);
            }
        #endif
        // Plants and leaves let sunlight through
        float translucent = float(abzaTerrainPorosity(abzaViewTexelMaterial(texel)) > 64.5 / 255.0);
        float emissive = abzaViewTexelEmission(texel, albedo, surfacePos);
        vec3 linearAlbedo = pow(albedo, vec3(2.2));
        float ambientShade;
        float directShade;
        abzaLatticeShade(surfacePos, texel.normal, ambientShade, directShade);
        #ifdef COMPANION_MATERIALS
            // Opaque surfaces only: water and glass (alpha below 1) keep their own look
            AbzaViewMaterial material;
            if (albedoTexel.a > 0.999 && abzaViewMaterial(abzaViewTexelClass(texel.id), linearAlbedo, material)) {
                return abzaViewClassedLight(material, linearAlbedo, texel.normal, rayDir, surfacePos, texel.blockLevel, texel.skyLevel, ambientShade, directShade) +
                    linearAlbedo * emissive * PBR_BRIGHTNESS * PI;
            }
        #endif
        return linearAlbedo * (abzaSurfaceLight(texel.blockLevel, texel.skyLevel, surfacePos, texel.normal, translucent, ambientShade, directShade) +
            emissive * PBR_BRIGHTNESS * PI);
    }
#endif

#ifdef ABZA_COMPANION
    // Bound by resource location in shaders.properties; without the mod Oculus binds Minecraft's missing texture
    uniform sampler2D scAlbedo;
    uniform sampler2D scData;
    uniform sampler2D scDistance;
    uniform sampler2D scInfo;

    #define ABZA_COMPANION_PROTOCOL 2
    #define ABZA_COMPANION_STEPS 40
    #define ABZA_COMPANION_REFINEMENTS 6
    // Surfaces closer than this (blocks) to the reflecting surface's own plane are not hits: the surface itself, what
    // lies level with it, and far water, a voxel high: 1/9 block above the water it continues
    #define ABZA_COMPANION_PLANE_MARGIN 0.2

    // True when the mod is installed, speaks this protocol and has drawn the cube at least once
    bool abzaCompanionLinked() {
        vec4 header = texelFetch(scInfo, ivec2(0, 0), 0);
        return abs(header.x - 4242.0) < 0.5 && abs(header.y - float(ABZA_COMPANION_PROTOCOL)) < 0.5 && header.z > 0.0;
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
        vec3 forward, up, right;
        if (face == 0)      { forward = vec3( 1.0, 0.0, 0.0); up = vec3(0.0, 1.0, 0.0); right = vec3( 0.0, 0.0,  1.0); }
        else if (face == 1) { forward = vec3(-1.0, 0.0, 0.0); up = vec3(0.0, 1.0, 0.0); right = vec3( 0.0, 0.0, -1.0); }
        else if (face == 2) { forward = vec3( 0.0, 1.0, 0.0); up = vec3(0.0, 0.0, 1.0); right = vec3( 1.0, 0.0,  0.0); }
        else if (face == 3) { forward = vec3( 0.0,-1.0, 0.0); up = vec3(0.0, 0.0,-1.0); right = vec3( 1.0, 0.0,  0.0); }
        else if (face == 4) { forward = vec3( 0.0, 0.0, 1.0); up = vec3(0.0, 1.0, 0.0); right = vec3(-1.0, 0.0,  0.0); }
        else                { forward = vec3( 0.0, 0.0,-1.0); up = vec3(0.0, 1.0, 0.0); right = vec3( 1.0, 0.0,  0.0); }
        vec2 uv = 0.5 + 0.5 * vec2(dot(d, right), dot(d, up)) / dot(d, forward);
        uv = clamp(uv, vec2(0.5 / faceSize), vec2(1.0 - 0.5 / faceSize));
        return (vec2(float(face % 3), float(face / 3)) + uv) / vec2(3.0, 2.0);
    }

    // Where a point relative to this frame's camera lies in the cube. Each face was drawn from where the camera was then,
    // so the point is looked up from its face's origin. Returns false where that face hasn't been drawn yet.
    bool abzaCompanionLookup(vec3 p, float faceSize, out vec3 fromOrigin, out vec2 coord) {
        int face = abzaCompanionFace(p);
        vec4 origin = texelFetch(scInfo, ivec2(1 + face, 0), 0);
        fromOrigin = p - origin.xyz;
        int originFace = abzaCompanionFace(fromOrigin);
        if (originFace != face) {
            face = originFace;
            origin = texelFetch(scInfo, ivec2(1 + face, 0), 0);
            fromOrigin = p - origin.xyz;
        }
        coord = abzaCompanionCoord(fromOrigin, face, faceSize);
        return origin.w >= 0.0;
    }

    // The lit colour of the cube's surface at an atlas coordinate; surfacePos is the surface point, relative to this
    // frame's camera, reached by a ray in direction rayDir
    vec3 abzaCompanionShade(vec2 coord, vec3 surfacePos, vec3 rayDir) {
        return abzaCompanionShadeTexel(textureLod(scAlbedo, coord, 0.0), textureLod(scData, coord, 0.0), surfacePos, rayDir);
    }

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
        vec3 fromOrigin;
        if (!abzaCompanionLookup(p, faceSize, fromOrigin, coord)) {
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
    // read in the ray's direction and count where they lie past the marched part of the ray. Returns 1 on a hit (its
    // atlas coordinate, its surface point relative to this frame's camera, and the distance travelled; abzaCompanionShade
    // lights it), 0 when the cube sees open sky in the ray's way, -1 where part of the cube hasn't been drawn yet or the
    // ray's way is unknown.
    int abzaCompanionTrace(vec3 worldPos, vec3 worldDir, vec3 planeNormal, out vec2 hitCoord, out vec3 hitPos, out float hitDistance) {
        hitCoord = vec2(0.0);
        hitPos = worldPos;
        hitDistance = 0.0;
        float faceSize = texelFetch(scInfo, ivec2(0, 0), 0).z;
        float range = texelFetch(scInfo, ivec2(7, 0), 0).z;
        float stepLength = 0.15;
        float t = 0.05;
        float previousT = 0.0;
        bool previousInFront = true;
        for (int i = 0; i < ABZA_COMPANION_STEPS; i++) {
            vec3 p = worldPos + worldDir * t;
            vec3 fromOrigin;
            vec2 coord;
            if (!abzaCompanionLookup(p, faceSize, fromOrigin, coord)) {
                return -1;
            }
            float surface = textureLod(scDistance, coord, 0.0).r;
            float behind = length(fromOrigin) - surface;
            bool inFront = surface <= 0.0 || behind <= 0.0;
            // A crossing: behind the surface by less than a step, or by any amount after a sample in front of it (a
            // surface seen at a grazing angle from the origin, such as a far floor or ceiling, lies far behind a sample
            // just past it along the line of sight)
            if (surface > 0.0 && behind > 0.0 && (previousInFront || behind < stepLength * 1.5 + 0.02 * surface)) {
                float frontT = previousT;
                float backT = t;
                for (int j = 0; j < ABZA_COMPANION_REFINEMENTS; j++) {
                    float middle = (frontT + backT) * 0.5;
                    abzaCompanionLookup(worldPos + worldDir * middle, faceSize, fromOrigin, coord);
                    surface = textureLod(scDistance, coord, 0.0).r;
                    if (surface > 0.0 && length(fromOrigin) > surface) {
                        backT = middle;
                    } else {
                        frontT = middle;
                    }
                }
                // A real crossing refines onto the surface. Passing behind an object's silhouette (seen from the
                // origin) refines onto the edge instead, where the surface jumps: no hit, keep tracing.
                vec3 crossing = worldPos + worldDir * backT;
                abzaCompanionLookup(crossing, faceSize, fromOrigin, coord);
                surface = textureLod(scDistance, coord, 0.0).r;
                if (abs(length(fromOrigin) - surface) < stepLength * 0.25 + 0.1 + 0.01 * surface) {
                    vec3 surfacePos = abzaCompanionSurfacePoint(crossing, fromOrigin, surface);
                    if (dot(surfacePos - worldPos, planeNormal) > ABZA_COMPANION_PLANE_MARGIN) {
                        hitCoord = coord;
                        hitPos = surfacePos;
                        hitDistance = backT;
                        return 1;
                    }
                }
            }
            if (length(p.xz) > range) {
                break;
            }
            previousInFront = inFront;
            previousT = t;
            t += stepLength;
            stepLength *= 1.12;
        }
        // Surfaces beyond the march, read in the ray's direction from the faces' origins: a hit only past the part of
        // the ray already marched, measured along the ray from its start
        vec3 farPoint = worldDir * 65536.0;
        vec3 fromOrigin;
        vec2 coord;
        if (!abzaCompanionLookup(farPoint, faceSize, fromOrigin, coord)) {
            return -1;
        }
        float surface = textureLod(scDistance, coord, 0.0).r;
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
        // a hit (a wall or ceiling crossed at a grazing angle, between two steps) means the ray's way is unknown: as
        // open sky it lit reflections indoors with full daylight, in patches that changed from frame to frame.
        return surface > 0.0 ? -1 : 0;
    }
#endif

#endif
