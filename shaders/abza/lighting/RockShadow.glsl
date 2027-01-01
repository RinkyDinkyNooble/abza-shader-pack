//
//  ABZA Shader: rock between a surface and the sun, from Shaders Companion's lattice. The shadow map holds only the faces of
//  the chunk meshes, as far as the render distance: rock is hollow in it, and sunlight gets into a cave at the foot of its
//  walls and wherever a face is missing, such as beside a block just broken. The lattice holds the blocks themselves.
//  For Deferred11 and the mirror views' lighting (abza/lighting/DirectLight.glsl)
//

#ifndef ABZA_ROCK_SHADOW_GLSL
#define ABZA_ROCK_SHADOW_GLSL

#if defined SHADOW_AND_SKY && defined LIGHT_LEAKING_FIX && defined FIX_CAVE_SUN
    #define ABZA_ROCK_SHADOW
#endif

#ifdef ABZA_ROCK_SHADOW
    #include "/abza/lattice/Lattice.glsl"

    // Blocks of rock on the way to the sun: up to the first number a surface keeps its sunlight (the soft edge of a real
    // opening), from the second on it has none
    const float ABZA_ROCK_THIN = 1.5;
    const float ABZA_ROCK_THICK = 3.5;
    // The most blocks looked at on the way
    #define ABZA_ROCK_STEPS 48

    // The sunlight that full, solid blocks leave a point relative to the camera, a little in front of its surface: 1 with
    // none on the way, 0 behind thick rock. skyLevel: the surface's sky light (0 to 1); from level 9 to 12 the test fades out.
    // Where the lattice doesn't know the blocks, or under open sky, the shadow map's answer stays
    float abzaRockShadow(vec3 pos, float skyLevel) {
        float share = clamp((0.8 - skyLevel) * 5.0, 0.0, 1.0);
        if (share <= 0.0 || !abzaLatticeStart()) {
            return 1.0;
        }
        vec3 start = pos + cameraPositionFract;
        ivec3 block = ivec3(floor(start));
        vec3 stepUp = vec3(greaterThanEqual(shadowDirection, vec3(0.0)));
        vec3 stepDir = stepUp * 2.0 - 1.0;
        vec3 tDelta = 1.0 / max(abs(shadowDirection), vec3(1e-6));
        vec3 tMax = (vec3(block) + stepUp - start) * stepDir * tDelta;
        float t = 0.0;
        float rock = 0.0;
        for (int i = 0; i < ABZA_ROCK_STEPS; i++) {
            ivec3 worldBlock = block + cameraPositionInt;
            uint cell = abzaLatticeCell(worldBlock);
            if (cell == 0u || ((cell >> 4) & 15u) == 15u) {
                break;
            }
            float next = min(tMax.x, min(tMax.y, tMax.z));
            if ((cell & (ABZA_LATTICE_SEE_THROUGH | ABZA_LATTICE_NO_COLLISION)) == 0u && abzaLatticeShapeOf(worldBlock) == uvec2(0xFFFFFFFFu)) {
                rock += next - t;
                if (rock >= ABZA_ROCK_THICK) {
                    break;
                }
            }
            vec3 axis = abzaLatticeAxis(tMax);
            t = next;
            block += ivec3(stepDir * axis);
            tMax += tDelta * axis;
        }
        return 1.0 - share * smoothstep(ABZA_ROCK_THIN, ABZA_ROCK_THICK, rock);
    }
#endif

#endif
