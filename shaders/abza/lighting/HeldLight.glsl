//
//  ABZA Shader: block light and sky light from their own sides on the hand and what is in it, in first person
//  (COMPANION_HELD_LIGHT, off by default). The game gives them one level of each, the eye's block's. Around the eye
//  Shaders Companion's lattice holds the levels of every block: where they rise is where the light comes from. Its sides
//  are the world's, so a gun turns in the light as the player turns.
//  Deferred12's vertices find the sides (ABZA_HELD_LIGHT_FIND, programs/common/Common.vert), its fragments use them.
//

#ifndef ABZA_HELD_LIGHT_GLSL
#define ABZA_HELD_LIGHT_GLSL

#ifdef COMPANION_HELD_LIGHT
    #define ABZA_HELD_LIGHT
#endif

#ifdef ABZA_HELD_LIGHT
    #ifdef ABZA_HELD_LIGHT_FIND
        // The way to more block light and to more sky light in the world, as long (0 to 1) as the light is one-sided;
        // w: the level at the eye (0 to 1)
        flat out vec4 abzaHeldLamps;
        flat out vec4 abzaHeldSky;

        #include "/abza/lattice/Lattice.glsl"

        // Blocks from the eye the light is compared over
        const float ABZA_HELD_LIGHT_REACH = 4.5;

        // Whether a block is known and keeps light out: no light in it and a full shape
        bool abzaHeldSolid(ivec3 block, uint cell) {
            return cell != 0u && (cell & (0xFFFu | ABZA_LATTICE_SEE_THROUGH)) == 0u && abzaLatticeShapeOf(block) == uvec2(0xFFFFFFFFu);
        }

        // Whether nothing solid stands between the eye and a point relative to it, its own block aside
        bool abzaHeldSees(vec3 offset) {
            float steps = ceil(max(abs(offset.x), max(abs(offset.y), abs(offset.z))));
            for (float i = 1.0; i < steps; i++) {
                ivec3 block = ivec3(floor(offset * (i / steps) + cameraPositionFract)) + cameraPositionInt;
                if (abzaHeldSolid(block, abzaLatticeCell(block))) {
                    return false;
                }
            }
            return true;
        }

        // The rise of light per block along each axis, by least squares, against the light there is on average (the sums of
        // light times place and of light, over the mean place and the spread of places)
        vec3 abzaHeldRise(vec4 sum, vec3 place, vec3 spread) {
            vec3 rise = (sum.xyz - place * sum.w) / ((spread + 0.25) * max(sum.w, 1e-5));
            float steepness = length(rise);
            // A lamp's light falls by about a third a block
            return rise * (clamp(steepness / 0.35, 0.0, 1.0) / max(steepness, 1e-5));
        }

        void abzaFindHeldLight() {
            abzaHeldLamps = vec4(0.0);
            abzaHeldSky = vec4(0.0);
            if (!abzaLatticeStart()) {
                return;
            }
            vec4 lamps = vec4(0.0);
            vec4 sky = vec4(0.0);
            vec3 place = vec3(0.0);
            vec3 spread = vec3(0.0);
            float weights = 0.0;
            for (int i = 0; i < 729; i++) {
                ivec3 around = ivec3(i % 9, i / 9 % 9, i / 81) - 4;
                vec3 offset = vec3(around) + 0.5 - cameraPositionFract;
                float weight = 1.0 - dot(offset, offset) / (ABZA_HELD_LIGHT_REACH * ABZA_HELD_LIGHT_REACH);
                ivec3 block = around + cameraPositionInt;
                uint cell = weight > 0.0 ? abzaLatticeCell(block) : 0u;
                if (cell == 0u || abzaHeldSolid(block, cell) || !abzaHeldSees(offset)) {
                    continue;
                }
                weight *= weight;
                float blockLight = weight * abzaLightCurve(float(max(cell & 15u, (cell >> 8) & 15u)) / 15.0, VANILLA_BLOCK_LIGHT_FADE);
                float skyLight = weight * abzaLightCurve(float((cell >> 4) & 15u) / 15.0, 0.75);
                lamps += vec4(offset, 1.0) * blockLight;
                sky += vec4(offset, 1.0) * skyLight;
                place += offset * weight;
                spread += offset * offset * weight;
                weights += weight;
            }
            if (weights > 0.0) {
                place /= weights;
                spread = spread / weights - place * place;
                uint cell = abzaLatticeCell(cameraPositionInt);
                abzaHeldLamps = vec4(abzaHeldRise(lamps, place, spread), float(cell & 15u) / 15.0);
                abzaHeldSky = vec4(abzaHeldRise(sky, place, spread), float((cell >> 4) & 15u) / 15.0);
            }
        }
    #else
        flat in vec4 abzaHeldLamps;
        flat in vec4 abzaHeldSky;

        // The share of a one-sided light that a surface takes: 1 over all directions on average, most toward the light.
        // found: the share of the surface's light the lattice knows of
        float abzaHeldSide(vec3 toward, vec3 normal, float found) {
            float oneSided = length(toward);
            float facing = 0.5 + 0.5 * dot(normal, toward) / max(oneSided, 1e-5);
            return mix(1.0, 3.0 * facing * facing, 0.65 * oneSided * clamp(found, 0.0, 1.0));
        }

        // What the hand's surface takes of its block light (x) and its sky light (y), by its normal in the world. A light
        // in the player's hands or another mod's moving light has no side here
        vec2 abzaHeldSides(vec3 normal, float blockLevel, float skyLevel, vec3 worldPos) {
            float level = blockLevel;
            #ifdef IS_IRIS
                level = max(level, abzaHeldLevel(length(worldPos + relativeEyePosition)));
            #endif
            return vec2(
                abzaHeldSide(abzaHeldLamps.xyz, normal, abzaLightCurve(abzaHeldLamps.w, VANILLA_BLOCK_LIGHT_FADE) / max(abzaLightCurve(level, VANILLA_BLOCK_LIGHT_FADE), 1e-5)),
                abzaHeldSide(abzaHeldSky.xyz, normal, abzaLightCurve(abzaHeldSky.w, 0.75) / max(abzaLightCurve(skyLevel, 0.75), 1e-5))
            );
        }
    #endif
#endif

#endif
