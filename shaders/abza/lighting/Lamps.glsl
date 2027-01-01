//
//  ABZA Shader: lamps, the beams Shaders Companion hands over (the mod's API.md, "Lamps", lamps protocol 1): flashlights and
//  gun lights in players' hands and other mods' lights; and lights that shine all round, the muzzle flashes of guns among them.
//  Each has a place, a direction and a soft edge (or none) and a shadow map of its own. abza/lighting/LampKeep.comp
//  (deferred10) copies them into a storage buffer, which takes no texture unit, so every program from deferred11 on reads this
//  frame's. Needs libs/Common.glsl and libs/GbufferData.glsl. ABZA_LAMP_PLANT_LATTICE: a program that has texture units for the
//  mod's lattice, by which light goes deeper into plants; ABZA_LAMP_MEADOW_LATTICE: one that has them for abzaLampMeadow alone.
//  ABZA_LAMPS_IN_AIR: one that lights no surfaces, and has no libs/GbufferData.glsl
//

#ifndef ABZA_LAMPS_GLSL
#define ABZA_LAMPS_GLSL

#ifdef ABZA_LAMPS

#include "/abza/lighting/LampData.glsl"
#if defined ABZA_LAMPS_GROUND && (defined ABZA_LAMP_PLANT_LATTICE || defined ABZA_LAMP_MEADOW_LATTICE)
    #define ABZA_LAMP_MEADOW
#endif
#if defined ABZA_LAMP_PLANT_LATTICE || defined ABZA_LAMP_MEADOW
    #include "/abza/lattice/Lattice.glsl"
#endif
#ifndef ABZA_LAMPS_IN_AIR
    #include "/abza/lighting/Sheen.glsl"
#endif

// A lamp's light right before its lens; a block lamp's on the blocks beside it is 1, the noon sun's 9.5. In a dark room the
// exposure rises until a tenth of a block lamp's light looks bright, and all that has much more is white
#define ABZA_LAMP_LIGHT 0.5
// At this share of its reach a lamp has half of that; from there on it falls off with the square of the distance
#define ABZA_LAMP_HALF 0.4
// What a plant passes on of the light that meets it from any side
#define ABZA_LAMP_THROUGH_PLANTS 0.5
// The least porosity of a plant lit by a beam's map without plants, a thin plant's (abzaTerrainPorosity): the mod's unlisted foliage
// has none of its own, and its sides turned away from the lamp were black
#define ABZA_LAMP_PLANT_POROSITY 0.5
// The light in plants fades over this many blocks behind the first thing it meets: where the lattice tells plants from walls,
// and where it doesn't, so that a wall lets none through. At 3 the shadows in a meadow come close to those by day, which the sky
// lights as well; at 4 they hardly change, but mobs' shadows on plants do
#define ABZA_LAMP_PLANT_DEPTH 3.0
#define ABZA_LAMP_PLANT_DEPTH_BLIND 1.0
// A shadow's edge on plants is this wide to each side, in blocks: about the sun's (Deferred11's soft shadows)
#define ABZA_LAMP_PLANT_BLUR 0.05
#define ABZA_LAMP_PLANT_SAMPLES 12
// The share of a beam's light that plants in the shadow of others get from around ("Sun-Style Flashlights")
#define ABZA_BEAM_PLANT_FILL 0.5
// abzaLampMeadow: what is left of a beam's light behind three blocks of plants, and none is lost behind one, a plant's own; over
// how many blocks toward the lamp they are counted, in steps of half a block, and from how many places on a disc this wide (blocks)
#define ABZA_LAMP_MEADOW_LEAST 0.6
#define ABZA_LAMP_MEADOW_BLOCKS 4.0
#define ABZA_LAMP_MEADOW_RAYS 4
#define ABZA_LAMP_MEADOW_RADIUS 0.6

#ifdef ABZA_LAMP_SHARE
    // How much of the light a reflection's ray found is the lamps', 0 to 1: lamps move faster than what is kept of rough
    // reflections (abza/reflections/ReflectionAccumulation.glsl). abzaLampsHere: the lamps' part of the light on the surface worked
    // out last, which abzaCountLamps sets against all of it
    float abzaLampShare = 0.0;
    vec3 abzaLampsHere = vec3(0.0);

    void abzaCountLamps(vec3 all) {
        abzaLampShare = max(abzaLampShare, clamp(dot(abzaLampsHere, vec3(1.0)) / max(dot(all, vec3(1.0)), 1e-6), 0.0, 1.0));
        abzaLampsHere = vec3(0.0);
    }
#else
    #define abzaCountLamps(all)
#endif

// A lamp at a point: fromLamp the point as seen from it, toLamp the way to it. Its light there without shadows, 0 outside
// its beam
struct AbzaLampHere {
    vec3 fromLamp;
    vec3 toLamp;
    vec3 light;
};

// pos relative to the camera
AbzaLampHere abzaLampAt(int row, vec3 pos) {
    vec4 place = abzaLampsInfo[row];
    vec4 way = abzaLampsInfo[row + 1];
    vec4 color = abzaLampsInfo[row + 2];
    AbzaLampHere here;
    here.fromLamp = pos - place.xyz;
    float blocks = length(here.fromLamp);
    here.toLamp = -here.fromLamp / max(blocks, 1e-4);
    float share = blocks / place.w;
    // The beam's edge by the cosine of the angle to its middle, from the edge's to the core's (1 for a lamp that shines all
    // round: it has no direction, and -1 for both)
    float beam = clamp((dot(-here.toLamp, way.xyz) - way.w) / max(color.w - way.w, 1e-5), 0.0, 1.0);
    beam *= beam * (3.0 - 2.0 * beam);
    beam *= clamp(1.0 - pow2(share * share), 0.0, 1.0) / (1.0 + pow2(share / ABZA_LAMP_HALF));
    here.light = color.rgb * (beam * ABZA_LAMP_LIGHT);
    return here;
}

float abzaLampDepth(int map, ivec2 texel) {
    texel = clamp(texel, ivec2(0), ivec2(ABZA_LAMP_MAP - 1));
    uint pair = abzaLampsDepth[(map * ABZA_LAMP_MAP + texel.y) * (ABZA_LAMP_MAP / 2) + (texel.x >> 1)];
    return float((texel.x & 1) == 0 ? pair & 0xFFFFu : pair >> 16) * (1.0 / 65535.0);
}

#if defined ABZA_LAMPS_SUN || defined ABZA_LAMPS_GROUND
    // Whether a lamp shines one way
    bool abzaIsBeam(int row) {
        return abzaLampsInfo[row + 1].w > -1.0;
    }
#endif
#ifdef ABZA_LAMPS_SUN
    // The sun's code lights those
    #include "/abza/lighting/Beam.glsl"
#endif

// Whether a surface is lit by a lamp's map without plants, so that no plant's outline falls on it. plant: abzaGroundPlant
// (abza/materials/BlockIds.glsl)
bool abzaLampLeavesPlants(int row, bool plant) {
    #ifdef ABZA_LAMPS_GROUND
        return plant && abzaLampsSolid() && abzaIsBeam(row);
    #else
        return false;
    #endif
}

// The map of a lamp, or the one without plants
int abzaLampMapOf(int row, bool withoutPlants) {
    return row / 5 - 1 + (withoutPlants ? ABZA_LAMPS_MOST : 0);
}

// What the plants before a plant leave of a beam's light in place of their shadows: the less the more blocks of them the light
// comes through. They are counted in the lattice, block by block, from places on a level disc turned by the noise (0 to 1), so no
// plant's shape shows in it. 1 where the lattice doesn't always reach. pos relative to the camera, blocks the way to the lamp
float abzaLampMeadow(vec3 pos, vec3 toLamp, float blocks, vec2 noise) {
    #ifdef ABZA_LAMP_MEADOW
        if (abzaLatticeStart()) {
            // The window moves in steps of 16 blocks. From the camera on it always covers half its size less 16 along each axis, and
            // the places counted lie up to 5 blocks from the point. By the window's own edge the shade would jump at each step
            vec3 left = 0.5 * vec3(abzaLatticeSize) - (16.0 + ABZA_LAMP_MEADOW_BLOCKS + ABZA_LAMP_MEADOW_RADIUS + 0.4) - abs(pos);
            float share = clamp(min(left.x, min(left.y, left.z)) / 8.0, 0.0, 1.0);
            if (share > 0.0) {
                vec3 start = pos + cameraPositionFract;
                float plants = 0.0;
                vec2 turn = vec2(cos(noise.x * 2.0 * PI), sin(noise.x * 2.0 * PI)) * ABZA_LAMP_MEADOW_RADIUS;
                for (int i = 0; i < ABZA_LAMP_MEADOW_RAYS; i++) {
                    vec2 aside = turn * sqrt((float(i) + 0.5) / float(ABZA_LAMP_MEADOW_RAYS));
                    turn = goldenRotate * turn;
                    vec3 from = start + vec3(aside.x, 0.0, aside.y);
                    for (float at = 0.5 * fract(noise.y + float(i) * 0.618034); at < min(blocks, ABZA_LAMP_MEADOW_BLOCKS); at += 0.5) {
                        plants += float((abzaLatticeCell(ivec3(floor(from + toLamp * at)) + cameraPositionInt) & ABZA_LATTICE_NO_COLLISION) != 0u);
                    }
                }
                plants *= 0.5 / float(ABZA_LAMP_MEADOW_RAYS);
                return 1.0 - (1.0 - ABZA_LAMP_MEADOW_LEAST) * share * smoothstep(1.0, 3.0, plants);
            }
        }
    #endif
    return 1.0;
}

// How many of the four texels of a row from this one on let light of this depth through, by the filter's weights
float abzaLampRow(int map, ivec2 texel, float depth, float part) {
    vec4 there = vec4(
        abzaLampDepth(map, texel), abzaLampDepth(map, texel + ivec2(1, 0)), abzaLampDepth(map, texel + ivec2(2, 0)), abzaLampDepth(map, texel + ivec2(3, 0))
    );
    return dot(step(vec4(depth), there), vec4(1.0 - part, 1.0, 1.0, part));
}

// Where a point as seen from a lamp lies in its map: x and y in texels from the corner of its side of the map (one side but for
// a lamp that shines all round), z along the view, in blocks
vec3 abzaLampPlace(int row, vec3 fromLamp, out ivec2 corner) {
    vec4 way = abzaLampsInfo[row + 1];
    vec4 right = abzaLampsInfo[row + 3];
    vec4 up = abzaLampsInfo[row + 4];
    float along;
    vec2 at;
    corner = ivec2(0);
    if (way.w <= -1.0) {
        // The face it lies on, by its largest coordinate; the other two are its place there
        vec3 away = abs(fromLamp);
        int axis = away.x >= away.y && away.x >= away.z ? 0 : away.y >= away.z ? 1 : 2;
        along = away[axis];
        at = (axis == 0 ? fromLamp.zy : axis == 1 ? fromLamp.xz : fromLamp.xy) / (max(along, 1e-4) * up.w);
        at = (at * 0.5 + 0.5) * vec2(ABZA_LAMP_FACE) - 0.5;
        corner = ivec2(fromLamp[axis] < 0.0 ? ABZA_LAMP_FACE.x : 0, axis * ABZA_LAMP_FACE.y);
    } else {
        along = dot(fromLamp, way.xyz);
        at = (vec2(dot(fromLamp, right.xyz), dot(fromLamp, up.xyz)) / along * 0.5 + 0.5) * float(ABZA_LAMP_MAP) - 0.5;
    }
    return vec3(at, along);
}

// The width of a texel of a lamp's map at a point as seen from it, in blocks
float abzaLampTexelBlocks(int row, vec3 fromLamp) {
    vec4 way = abzaLampsInfo[row + 1];
    bool allRound = way.w <= -1.0;
    vec3 away = abs(fromLamp);
    return 2.0 * max(allRound ? max(away.x, max(away.y, away.z)) : dot(fromLamp, way.xyz), 0.0) * abzaLampsInfo[row + 4].w /
        float(allRound ? ABZA_LAMP_FACE.y : ABZA_LAMP_MAP);
}

// The share of a lamp's light that reaches a point on a surface that faces the way faces (its geometry normal, turned to the
// lamp). map: abzaLampMapOf; wide: a filter 3 texels across, else one of a texel
float abzaLampShadow(int row, int map, vec3 fromLamp, vec3 faces, bool wide) {
    // The point is lifted off its surface by as much as the filter is wide there, so the surface doesn't shade itself
    vec3 lifted = fromLamp + faces * (0.01 + (wide ? 2.2 : 1.4) * abzaLampTexelBlocks(row, fromLamp));
    ivec2 corner;
    vec3 place = abzaLampPlace(row, lifted, corner);
    if (place.z <= 0.05) {
        return 1.0;
    }
    float depth = place.z / abzaLampsInfo[row].w - 1.5 / 65535.0;
    vec2 at = place.xy;
    vec2 part = at - floor(at);
    corner += ivec2(floor(at));
    if (wide) {
        corner -= 1;
        return (abzaLampRow(map, corner, depth, part.x) * (1.0 - part.y) + abzaLampRow(map, corner + ivec2(0, 1), depth, part.x) +
            abzaLampRow(map, corner + ivec2(0, 2), depth, part.x) + abzaLampRow(map, corner + ivec2(0, 3), depth, part.x) * part.y) / 9.0;
    }
    vec4 there = vec4(
        abzaLampDepth(map, corner), abzaLampDepth(map, corner + ivec2(1, 0)), abzaLampDepth(map, corner + ivec2(0, 1)), abzaLampDepth(map, corner + ivec2(1, 1))
    );
    vec4 open = step(vec4(depth), there);
    return mix(mix(open.x, open.y, part.x), mix(open.z, open.w, part.x), part.y);
}

// How far light may come through plants to a point relative to the camera. x: the blocks it fades over; y: the blocks toward the
// lamp with nothing solid in them (plants, leaves and glass aren't solid, closed doors are)
vec2 abzaLampPlantDepth(vec3 pos, vec3 toLamp) {
    #ifdef ABZA_LAMP_PLANT_LATTICE
        vec3 start = pos + cameraPositionFract;
        if (abzaLatticeStart() && abzaLatticeCell(ivec3(floor(start)) + cameraPositionInt) != 0u) {
            // A step for each of the lattice's quarter blocks
            for (float blocks = 0.125; blocks < ABZA_LAMP_PLANT_DEPTH; blocks += 0.25) {
                vec3 at = start + toLamp * blocks;
                ivec3 block = ivec3(floor(at)) + cameraPositionInt;
                uint cell = abzaLatticeCell(block);
                if (cell != 0u && (cell & (ABZA_LATTICE_SEE_THROUGH | ABZA_LATTICE_NO_COLLISION)) == 0u &&
                    abzaLatticeShapeHas(abzaLatticeShapeOf(block), ivec3(fract(at) * 4.0))) {
                    // (what is solid begins up to a quarter block before the step that finds it)
                    return vec2(ABZA_LAMP_PLANT_DEPTH, blocks - 0.25);
                }
            }
            return vec2(ABZA_LAMP_PLANT_DEPTH);
        }
    #endif
    return vec2(ABZA_LAMP_PLANT_DEPTH_BLIND);
}

// The same on a plant, as the sun lights plants. x: the share that comes straight; y: the share that comes through what stands
// before the point, which fades with the blocks since the light met it. map: abzaLampMapOf; depth: abzaLampPlantDepth. wide: a soft
// edge, for the anti-aliasing to smooth, by the noise (0 to 1)
vec2 abzaLampPlantShadow(int row, int map, vec3 fromLamp, vec3 toLamp, vec3 faces, vec2 depth, bool wide, vec2 noise) {
    float reach = abzaLampsInfo[row].w;
    float texelBlocks = abzaLampTexelBlocks(row, fromLamp);
    vec3 lifted = fromLamp + faces * (0.01 + 1.4 * texelBlocks);
    ivec2 corner;
    if (!wide) {
        vec3 place = abzaLampPlace(row, lifted, corner);
        if (place.z <= 0.05) {
            return vec2(1.0, 0.0);
        }
        vec2 part = place.xy - floor(place.xy);
        corner += ivec2(floor(place.xy));
        vec4 there = vec4(
            abzaLampDepth(map, corner), abzaLampDepth(map, corner + ivec2(1, 0)), abzaLampDepth(map, corner + ivec2(0, 1)), abzaLampDepth(map, corner + ivec2(1, 1))
        );
        vec4 weights = vec4((1.0 - part.x) * (1.0 - part.y), part.x * (1.0 - part.y), (1.0 - part.x) * part.y, part.x * part.y);
        vec4 behind = place.z - there * reach;
        vec4 open = step(behind, vec4(1.5 / 65535.0 * reach));
        vec4 left = clamp(1.0 - behind / depth.x, 0.0, 1.0) * step(behind, vec4(depth.y));
        return vec2(dot(open, weights), dot((1.0 - open) * left * left, weights));
    }
    // The samples lie on the plant's own plane, so it doesn't shade itself
    vec3 across = cross(faces, toLamp);
    across *= inversesqrt(max(dot(across, across), 1e-6));
    vec3 down = cross(faces, across);
    float blur = max(ABZA_LAMP_PLANT_BLUR, 1.5 * texelBlocks);
    vec2 turn = vec2(cos(noise.x * 2.0 * PI), sin(noise.x * 2.0 * PI)) * blur;
    vec2 sum = vec2(0.0);
    for (int i = 0; i < ABZA_LAMP_PLANT_SAMPLES; i++) {
        vec2 offset = turn * sqrt((float(i) + noise.y) / float(ABZA_LAMP_PLANT_SAMPLES));
        turn = goldenRotate * turn;
        vec3 place = abzaLampPlace(row, lifted + across * offset.x + down * offset.y, corner);
        float behind = place.z - abzaLampDepth(map, corner + ivec2(floor(place.xy + 0.5))) * reach;
        if (place.z <= 0.05 || behind <= 1.5 / 65535.0 * reach) {
            sum.x += 1.0;
        } else if (behind < depth.y) {
            sum.y += pow2(clamp(1.0 - behind / depth.x, 0.0, 1.0));
        }
    }
    return sum / float(ABZA_LAMP_PLANT_SAMPLES);
}

#ifndef ABZA_LAMPS_IN_AIR
// The lamps' light on an opaque surface, on screen (Deferred11), in the mirror views (deferred14) and in reflections of blocks
// with a material: the diffuse light, the highlight and the sheen, as abzaDirectLight has them of the sun. pos relative to the
// camera, stillPos the same as the shadow maps have it (abza/lighting/PlantSway.glsl); viewDir from the eye to the surface and
// both normals in world space. groundPlant: abzaGroundPlant, whatever its porosity; wide: the soft filters, on plants with this
// noise (0 to 1)
vec3 abzaLampLight(
    AbzaMaterial material, vec3 albedo, vec3 pos, vec3 stillPos, vec3 geoNormal, vec3 normal, vec3 viewDir, float materialID, float porosity,
    bool groundPlant, bool wide, vec2 noise
) {
    vec3 sum = vec3(0.0);
    int rows = abzaLampCount() * 5;
    for (int row = 5; row <= rows; row += 5) {
        // The player's hand isn't drawn where it is in the world, so the lamp in it doesn't light it
        if (materialID == float(MAT_HAND) && abzaLampsInfo[row + 3].w > 0.5) {
            continue;
        }
        bool withoutPlants = abzaLampLeavesPlants(row, groundPlant);
        // What light comes through
        float porous = withoutPlants ? max(porosity, ABZA_LAMP_PLANT_POROSITY) : porosity;
        bool plant = porous > 64.5 / 255.0;
        AbzaLampHere here = abzaLampAt(row, pos);
        float NdotL = clamp(dot(normal, here.toLamp), 0.0, 1.0);
        float side = dot(geoNormal, here.toLamp);
        // Where the surface itself turns away, its normal map brings no light back
        NdotL *= clamp(side * 16.0, 0.0, 1.0);
        if (here.light.r + here.light.g + here.light.b <= 1e-6 || (NdotL <= 0.0 && !plant)) {
            continue;
        }
        int map = abzaLampMapOf(row, withoutPlants);
        if (withoutPlants) {
            here.light *= abzaLampMeadow(pos, here.toLamp, length(here.fromLamp), wide ? noise : vec2(0.5));
        }
        #ifdef ABZA_LAMPS_SUN
            if (abzaIsBeam(row)) {
                abzaBeamStart(row, here.toLamp);
                #ifdef ABZA_LAMPS_GROUND
                    if (withoutPlants) {
                        abzaBeamOnPlant();
                    }
                #endif
                #ifdef ABZA_BEAM_SURFACES
                    // (in the shadow pass' maps plants sway as on screen)
                    vec3 mapPos = abzaBeamThrough ? pos : stillPos;
                    vec2 plantDepth = plant ? abzaLampPlantDepth(pos, here.toLamp) : vec2(0.0);
                    // (nothing comes through a plant from a closed door or a wall right before it, where the lattice knows of one)
                    float lets = plantDepth.y >= 1.5 || plantDepth.x < ABZA_LAMP_PLANT_DEPTH ? porous : 0.0;
                    sum += abzaBeamLight(material, albedo, lets, here.light, mapPos, geoNormal, normal, viewDir, materialID, wide, noise);
                    if (plant && !withoutPlants) {
                        // By day the sky lights the shadows in plants, at night nothing would, and they were black copies of the blades
                        // before them: the light that what stands around passes on, as the lamps' own look has it
                        float around = abzaLampPlantShadow(
                            row, map, here.fromLamp + (mapPos - pos), here.toLamp, side < 0.0 ? -geoNormal : geoNormal, plantDepth, wide, noise
                        ).y;
                        sum += here.light * albedo * abzaDiffuseWeight(material, clamp(dot(-viewDir, normal), 0.0, 1.0)) * (around * ABZA_BEAM_PLANT_FILL);
                    }
                #else
                    // A material a ray found (abzaViewClassedLight)
                    float NdotV = clamp(dot(-viewDir, normal), 0.0, 1.0);
                    sum += here.light * NdotL * abzaBeamSurfaceShadow(pos, geoNormal, side) *
                        (albedo * abzaDiffuseWeight(material, NdotV) + abzaSunHighlight(material, viewDir, here.toLamp, normal, NdotL, NdotV));
                #endif
                continue;
            }
        #endif
        vec3 fromLamp = here.fromLamp + (stillPos - pos);
        vec3 faces = side < 0.0 ? -geoNormal : geoNormal;
        vec2 shadow = plant ? abzaLampPlantShadow(row, map, fromLamp, here.toLamp, faces, abzaLampPlantDepth(pos, here.toLamp), wide, noise) :
            vec2(abzaLampShadow(row, map, fromLamp, faces, wide), 0.0);
        if (shadow.x + shadow.y <= 0.0) {
            continue;
        }
        float NdotV = clamp(dot(-viewDir, normal), 0.0, 1.0);
        vec3 diffuse = albedo * abzaDiffuseWeight(material, NdotV);
        vec3 highlight = abzaSunHighlight(material, viewDir, here.toLamp, normal, NdotL, NdotV) +
            abzaSunSheen(viewDir, here.toLamp, normal, NdotL, NdotV, material.smoothness, material.metalness, materialID);
        float through = plant ? max(NdotL, ABZA_LAMP_THROUGH_PLANTS) : NdotL;
        sum += here.light * (shadow.x * (diffuse * through + highlight * NdotL) + shadow.y * ABZA_LAMP_THROUGH_PLANTS * diffuse);
    }
    return sum;
}

// The lamps' light that meets a surface off screen, to be multiplied by its colour (abzaSurfaceLight). translucent: 1 on plants and
// leaves; groundPlant: abzaGroundPlant
vec3 abzaLampSurfaceLight(vec3 pos, vec3 normal, float translucent, bool groundPlant) {
    vec3 sum = vec3(0.0);
    int rows = abzaLampCount() * 5;
    for (int row = 5; row <= rows; row += 5) {
        AbzaLampHere here = abzaLampAt(row, pos);
        bool withoutPlants = abzaLampLeavesPlants(row, groundPlant);
        // (light comes through every plant, as in abzaLampLight)
        float porous = withoutPlants ? 1.0 : translucent;
        int map = abzaLampMapOf(row, withoutPlants);
        if (withoutPlants && here.light.r + here.light.g + here.light.b > 1e-6) {
            here.light *= abzaLampMeadow(pos, here.toLamp, length(here.fromLamp), vec2(0.5));
        }
        #ifdef ABZA_LAMPS_SUN
            if (abzaIsBeam(row)) {
                if (here.light.r + here.light.g + here.light.b > 1e-6) {
                    abzaBeamStart(row, here.toLamp);
                    #ifdef ABZA_LAMPS_GROUND
                        if (withoutPlants) {
                            abzaBeamOnPlant();
                        }
                    #endif
                    sum += abzaBeamSurfaceLight(here.light, pos, normal, porous);
                }
                continue;
            }
        #endif
        float NdotL = dot(normal, here.toLamp);
        float lit = mix(max(NdotL, 0.0), max(NdotL, ABZA_LAMP_THROUGH_PLANTS), porous);
        if (here.light.r + here.light.g + here.light.b > 1e-6 && lit > 0.0) {
            vec3 faces = NdotL < 0.0 ? -normal : normal;
            if (porous > 0.5) {
                vec2 shadow = abzaLampPlantShadow(row, map, here.fromLamp, here.toLamp, faces, vec2(ABZA_LAMP_PLANT_DEPTH_BLIND), false, vec2(0.0));
                sum += here.light * (shadow.x * lit + shadow.y * ABZA_LAMP_THROUGH_PLANTS);
            } else {
                sum += here.light * lit * abzaLampShadow(row, map, here.fromLamp, faces, false);
            }
        }
    }
    return sum;
}

// The lamps on what is see-through (Composite5): their highlight, and on particles, by how opaque they are, their light.
// particle: the colour of one, 0 on water and glass
vec3 abzaLampFrontLight(
    AbzaMaterial material, vec3 particle, bool isParticle, float porosity, vec3 pos, vec3 geoNormal, vec3 normal, vec3 viewDir, float materialID
) {
    vec3 sum = vec3(0.0);
    int rows = abzaLampCount() * 5;
    for (int row = 5; row <= rows; row += 5) {
        if (materialID == float(MAT_HAND) && abzaLampsInfo[row + 3].w > 0.5) {
            continue;
        }
        AbzaLampHere here = abzaLampAt(row, pos);
        #if defined ABZA_LAMPS_SUN && defined ABZA_BEAM_SURFACES
            if (abzaIsBeam(row)) {
                if (here.light.r + here.light.g + here.light.b > 1e-6) {
                    abzaBeamStart(row, here.toLamp);
                    sum += abzaBeamFrontLight(material, particle, isParticle, porosity, here.light, pos, geoNormal, normal, viewDir, materialID);
                }
                continue;
            }
        #endif
        float NdotL = isParticle ? 1.0 : clamp(dot(normal, here.toLamp), 0.0, 1.0);
        if (here.light.r + here.light.g + here.light.b <= 1e-6 || NdotL <= 0.0) {
            continue;
        }
        float shadow = abzaLampShadow(row, abzaLampMapOf(row, false), here.fromLamp, isParticle ? here.toLamp : normal, true);
        vec3 highlight = isParticle ? vec3(0.0) : abzaSunHighlight(material, viewDir, here.toLamp, normal, NdotL, clamp(dot(-viewDir, normal), 0.0, 1.0)) * NdotL;
        sum += here.light * shadow * (particle + highlight);
    }
    return sum;
}
#endif

#endif
#endif
