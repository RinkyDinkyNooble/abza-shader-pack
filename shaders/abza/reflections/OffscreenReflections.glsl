//
//  ABZA Shader: reflections of what screen-space reflection can't see
//
//  Defining ABZA_COMPANION_DEBUG_VIEW (menu: COMPANION_DEBUG_VIEW) colours every ray traced through the companion cube:
//  green a hit, blue open sky, red a face not drawn yet or a way it can't tell, orange solid blocks in the mod's lattice
//  where the cube has no hit; and rays from the mirror view's plane:
//  yellow a hit, cyan open sky, magenta a part of the view the mod didn't draw. Screen-space reflection keeps its colours.
//

#ifdef COMPANION_DEBUG_VIEW
    #define ABZA_COMPANION_DEBUG_VIEW
#endif

#include "/abza/reflections/RoughSource.glsl"

// Smoothness from which a block mirrors: a ray nothing is known about takes the surface's own sky light there
#define ABZA_MIRROR_SMOOTHNESS 0.92

#include "/abza/reflections/SurfaceLight.glsl"
#include "/abza/reflections/ViewMaterial.glsl"
#include "/abza/reflections/Voxels.glsl"
#include "/abza/reflections/PlayerModel.glsl"
#include "/abza/reflections/Companion.glsl"
#include "/abza/reflections/Mirror.glsl"
#ifdef ABZA_COMPANION
    #include "/abza/reflections/LatticeLight.glsl"

    // Solid matter in a reflection ray's way in Shaders Companion's lattice, from a point relative to the camera on a surface
    // with normal worldGeoNormal: within 24 blocks, the ray counting as clear once it climbs under open sky, where the cube
    // shows open sky in its way (open); else within 48 blocks, to its end. On a hit returns the distance travelled (color.w)
    // and, where the cube shows the surface there, inCube with the cube's atlas coordinate and surface point for
    // abzaCompanionShade; elsewhere abzaLatticeLit's light. ends: the cell the ray left the lattice in without a hit (0 where
    // there is none). panes: the walk looks for the first pane of glass too (abzaLatticePane); behindPane: the ray goes on
    // behind a pane, where the cube sees nothing
    bool abzaLatticeReflection(vec3 worldPos, vec3 worldGeoNormal, vec3 worldDir, bool open, bool panes, bool behindPane, out vec4 color, out bool inCube, out vec2 cubeCoord, out vec3 cubePos, out uint ends) {
        color = vec4(0.0);
        inCube = false;
        cubeCoord = vec2(0.0);
        cubePos = vec3(0.0);
        ends = 0u;
        if (!abzaLatticeStart()) {
            return false;
        }
        vec3 start = worldPos + worldGeoNormal * 0.25;
        float distance;
        vec3 normal;
        uint hit;
        ivec3 block;
        int mode = panes ? (open ? ABZA_LATTICE_WALK_PANES : ABZA_LATTICE_WALK_PANES_TO_END) : (open ? ABZA_LATTICE_WALK_SOLID : ABZA_LATTICE_WALK_SOLID_TO_END);
        if (abzaLatticeWalk(start, worldDir, open ? 24.0 : 48.0, open ? 48 : 96, mode, 0.0, distance, normal, ends, hit, block) != 1) {
            return false;
        }
        normal = dot(normal, normal) > 0.5 ? normal : -worldDir;
        vec3 hitPos = start + worldDir * distance;
        color.w = distance + 0.25;
        inCube = !behindPane && abzaCompanionLinked() && abzaCompanionSurfaceAt(hitPos - worldDir * 0.02, cubeCoord, cubePos);
        if (!inCube) {
            color.rgb = abzaLatticeLit(hitPos, normal, worldDir, ends, hit, abzaLatticeColoursStart() ? abzaLatticeColours(block + cameraPositionInt) : 0u);
        }
        return true;
    }
#endif

// Whether the hand's and held items' rays go through the cube and the lattice instead of screen-space steps
// (COMPANION_HELD_ITEMS): the cube leaves the local player out, so a ray from the hand finds what is around the camera
#define ABZA_HELD_OFFSCREEN false
#ifdef COMPANION_HELD_ITEMS
    #ifdef ABZA_COMPANION
        #undef ABZA_HELD_OFFSCREEN
        #define ABZA_HELD_OFFSCREEN true
    #endif
#endif

// What the mod's mirror view shows a ray. result: 1 a surface (light: its light, w the distance travelled), 0 open sky, -1
// nothing: the screen and the rest answer. share: above 0 while the plane fades in, when light goes over that answer by as much
struct AbzaMirrorAnswer {
    int result;
    float share;
    vec4 light;
};

// For a reflection ray from a point in view space, before screen-space reflection: the mirror view, when the point lies on
// its plane. noise: 0 to 1
AbzaMirrorAnswer abzaMirrorFirst(vec3 viewPos, vec3 viewGeoNormal, vec3 viewRayDir, float noise) {
    AbzaMirrorAnswer answer = AbzaMirrorAnswer(-1, 0.0, vec4(0.0));
    #ifdef ABZA_MIRROR
        float fadeIn;
        float farRange;
        answer.result = abzaMirrorReflection(viewToWorldPos(viewPos), mat3(gbufferModelViewInverse) * viewGeoNormal,
            mat3(gbufferModelViewInverse) * viewRayDir, answer.light, fadeIn, farRange);
        #ifdef ABZA_FAR_TERRAIN
            // A mirror view without the far terrain (the mod's farTerrainInViews off): where it shows open sky, screen-space
            // reflection looks for far terrain on screen
            if (answer.result == 0 && abzaFarDrawn() && farRange <= 0.0) {
                answer.result = -1;
            }
        #endif
        #ifdef ABZA_COMPANION_DEBUG_VIEW
            if (answer.result == 2) {
                answer.result = 1;
            } else if (answer.result >= 0) {
                answer.light = vec4(answer.result == 1 ? vec3(200.0, 200.0, 0.0) : vec3(0.0, 200.0, 200.0), 1.0);
                answer.result = 1;
            }
        #endif
        // A plane the mirror view has just taken over fades in from the reflection without it, so a surface doesn't jump from
        // one to the other in a frame: what the view shows is laid over it, its open sky taken by a growing share of the pixels
        // (all of them once it has faded in: the noise reaches 1)
        if (answer.result == 1 && fadeIn < 1.0) {
            answer.share = fadeIn;
            answer.result = -1;
        } else if (fadeIn < 1.0 && noise >= fadeIn) {
            answer.result = -1;
        }
    #endif
    return answer;
}

// What is known of a ray that met nothing on screen. hit: a surface off screen (light: its light, w the distance travelled).
// Without one, sky: the share of the sky behind the ray, 1 where the cube has nothing in its way within its range, from 0 to 1
// where nothing tells what it reaches (abzaUnknownSky; rest: the light of what isn't sky), -1 to leave it to the surface's own
// sky light. pane: for a ray from glass or water, the first pane of glass before that: its own light, w its distance, 0 without
// one; through: what it lets through of the light behind it
struct AbzaOffscreenAnswer {
    bool hit;
    vec4 light;
    float sky;
    vec3 rest;
    vec4 pane;
    vec3 through;
};

// Nothing is known of a ray
AbzaOffscreenAnswer abzaNoAnswer() {
    return AbzaOffscreenAnswer(false, vec4(0.0), -1.0, vec3(0.0), vec4(0.0), vec3(1.0));
}

// For a ray from a point in view space on a surface of this smoothness with levels block and sky light: the companion mod's
// cube first, then solid blocks in its lattice; without the mod's views the voxel copy of the terrain; then the player, where
// they stand in front of that (not for a ray from what they hold). A surface the cube shows, found by its own trace or the
// lattice's, is lit once at the end, from the cube. A ray from far terrain (farSurface; the mod's or Voxy's) starts outside the
// cube, the voxel copy and the lattice, which hold the world around the camera: no hit, the sky answers. mirrors: the surface is
// glass or water: its ray meets the first pane of glass in its way, in the cube or the lattice, and goes on behind it in the lattice
AbzaOffscreenAnswer abzaOffscreenReflection(vec3 viewPos, vec3 viewGeoNormal, vec3 viewRayDir, float smoothness, vec2 levels, bool farSurface, bool held, bool mirrors) {
    AbzaOffscreenAnswer answer = abzaNoAnswer();
    if (farSurface) {
        return answer;
    }
    vec3 worldGeoNormal = mat3(gbufferModelViewInverse) * viewGeoNormal;
    vec3 traceStart = viewToWorldPos(viewPos) + worldGeoNormal * 0.02;
    vec3 traceDir = mat3(gbufferModelViewInverse) * viewRayDir;
    #ifdef ABZA_WSR
        answer.hit = abzaVoxelReflection(traceStart, traceDir, answer.light);
    #endif
    #ifdef ABZA_COMPANION
        bool cubeHit = false;
        vec2 cubeCoord = vec2(0.0);
        vec3 cubePos = vec3(0.0);
        int result = -2;
        bool fromLattice = false;
        if (abzaCompanionLinked()) {
            result = abzaCompanionTrace(traceStart, traceDir, worldGeoNormal, 0.0,
                smoothness < ABZA_MIRROR_SMOOTHNESS ? ABZA_COMPANION_BLURRED_REFINEMENTS : ABZA_COMPANION_REFINEMENTS, mirrors, cubeCoord, cubePos, answer.light.w);
            answer.hit = result == 1;
            cubeHit = answer.hit;
            answer.sky = result == 0 ? 1.0 : -1.0;
        }
        // The pane of glass the cube shows, where the ray goes on from; without one the lattice's walk looks for one
        bool pane = false;
        vec2 paneCoord = cubeCoord;
        vec3 panePos = cubePos;
        bool panes = false;
        #ifdef ABZA_COMPANION_WATER
            if (mirrors) {
                panes = true;
                if (cubeHit && abzaCompanionPane(cubeCoord, traceDir, answer.through)) {
                    pane = true;
                    panes = false;
                    answer.pane.w = max(answer.light.w, 1e-3);
                    answer.hit = false;
                } else {
                    answer.through = vec3(1.0);
                }
            }
        #endif
        if (!answer.hit) {
            uint ends;
            answer.hit = abzaLatticeReflection(pane ? panePos : traceStart, pane ? vec3(0.0) : worldGeoNormal, traceDir, result == 0, panes, pane,
                answer.light, cubeHit, cubeCoord, cubePos, ends);
            fromLattice = answer.hit;
            if (!answer.hit && (pane || result == -1 && smoothness < ABZA_MIRROR_SMOOTHNESS)) {
                answer.sky = abzaUnknownSky(pane ? panePos : traceStart, traceDir, ends != 0u ? abzaLatticeLevels(ends) : levels, answer.rest);
            }
            if (panes && abzaLatticePaneAt > 0.0) {
                answer.pane.w = abzaLatticePaneAt + 0.25;
                answer.through = abzaGlassStain(abzaLatticeFaceColour(abzaLatticePane, false), float(abzaLatticePane >> 30) / 3.0);
            }
        }
        #ifdef ABZA_COMPANION_DEBUG_VIEW
            if (result >= -1) {
                answer.light = vec4(fromLattice ? vec3(200.0, 100.0, 0.0) : answer.hit ? vec3(0.0, 200.0, 0.0) : result == 0 ? vec3(0.0, 0.0, 200.0) : vec3(200.0, 0.0, 0.0), 1.0);
                answer.hit = true;
                answer.pane.w = 0.0;
                return answer;
            }
        #endif
        if (cubeHit || pane) {
            vec3 shown = abzaCompanionShade(pane ? paneCoord : cubeCoord, pane ? panePos : cubePos, traceDir, pane);
            if (pane) {
                answer.pane.rgb = shown;
            } else {
                answer.light.rgb = shown;
            }
        }
    #endif
    #ifdef ABZA_WSR_PLAYER
        vec4 player;
        if (!held && abzaPlayerReflection(traceStart, traceDir, answer.pane.w > 0.0 ? answer.pane.w : answer.hit ? answer.light.w : float(WORLD_REFLECTION_DISTANCE), player)) {
            answer.light = player;
            answer.hit = true;
            answer.pane.w = 0.0;
        }
    #endif
    return answer;
}
