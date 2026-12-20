//
//  ABZA Shader: fog that belongs to the world ("World-Space Fog"), from Shaders Companion's fog data (the mod's
//  API.md, "Fog"). The mod says where fog lies (the land that collects it, the layers of the styles its
//  biomes have, the hour and the weather), where rain falls and, around the camera, how much outside air, sky light and
//  lamp light each block gets and how the air moves; this pack shapes, lights and draws it. Nothing here asks where the
//  camera stands: fog in a cave's mouth is as thick and as bright seen from inside as from outside. Points are relative to
//  the camera, in world axes.
//
//  The info comes from the copy abza/sky/PlaceWeather.glsl keeps. A program that defines ABZA_WF_KEPT_MAP takes the ground
//  map from there too, coarser, and does without the near field and the flow: no texture units at all.
//

#ifndef ABZA_WORLD_FOG_GLSL
#define ABZA_WORLD_FOG_GLSL

#ifdef ABZA_WORLD_FOG

#include "/abza/WorldPlace.glsl"
#ifndef ABZA_WF_KEPT_MAP
    #include "/abza/liquids/RainCover.glsl"
    #include "/abza/sky/NearAir.glsl"
    uniform sampler3D scFogMap;
    #ifdef COMPANION_FOG_FLOW
        uniform sampler3D scFogFlow;
        #define ABZA_WF_FLOW
    #endif
#endif

// Blocks over which the near field fades out
#define ABZA_WF_NEAR_FADE 9.0
// The ground map's blocks across, and how far from its centre it is read
#define ABZA_WF_MAP_BLOCKS 8192.0
#define ABZA_WF_MAP_FADE 3600.0
// Blocks before a surface in which the light and air it lies in count, instead of the open air's, past the near field
#define ABZA_WF_OPEN_END 64.0
// What a layer's height counts from
#define ABZA_WF_FROM_LAND 0
#define ABZA_WF_FROM_HOLLOWS 2
// Seconds in which the billows carried by the flow start over (two sets in turn), how many blocks they are carried at most,
// and how fast (blocks a second) the air must move apart from the wind to carry them, from where it starts to all of it
#define ABZA_WF_CARRY 5.12
#define ABZA_WF_CARRY_FROM 0.2
#define ABZA_WF_CARRY_FULL 0.6
#define ABZA_WF_CARRY_MOST 8.0
// How much stronger than in still air billows and wisps get where the air moves, and the speed (blocks a second) of the most
#define ABZA_WF_STIR 1.2
#define ABZA_WF_STIR_FULL 2.5
// A layer only says where fog may lie: noise in all three directions makes its bodies, of all sizes up to the layer's own, so
// that nothing of it is level.
// The mod's FogInfo.java has numbers that follow from these three, and has to change with them (tools/check.py compares them):
// - how many half thicknesses from its middle the bodies reach, and how many the layer lifts and sinks by on top of its swell:
//   FogInfo.java says a layer reaches so many of its thicknesses (REACH, half of the two together) and its swell from its middle
// - the billows (blocks over the layer's size) after which FogInfo.java starts a layer's drift over (WRAP_BILLOWS): every
//   noise of the drift repeats there in x and z, so nothing jumps
#define ABZA_WF_SPREAD 3.2
#define ABZA_WF_LIFT 2.0
#define ABZA_WF_REPEAT 384.0
// Half thicknesses from its middle within which most of its fog lies
#define ABZA_WF_MASS 1.9
// How strongly the bodies' shapes stand out
#define ABZA_WF_CONTRAST 1.9
// The thin fog between the bodies, a share of theirs
#define ABZA_WF_BETWEEN 0.1
// Blocks from the camera up to which fog shows its finest wisps, where they are gone, and about their size (blocks)
#define ABZA_WF_WISPS_FULL 10.0
#define ABZA_WF_WISPS_END 32.0
#define ABZA_WF_WISP_SIZE 4.5
// The mod's gusts thin the fog the flow carries in the open by this much on average
#define ABZA_WF_GUSTS 1.09

// "Volumetric fog density" and its morning and noon shares over their defaults: 1 at the defaults
#ifdef VOLUMETRIC_FOG_DENSITY
    #define ABZA_WF_DENSITY(lowSun) (VOLUMETRIC_FOG_DENSITY * mix(VOLUMETRIC_FOG_NOON_DENSITY / 0.1, VOLUMETRIC_FOG_MORNING_DENSITY / 2.0, lowSun))
#else
    #define ABZA_WF_DENSITY(lowSun) 1.0
#endif

// The styles' layers: in a compute pass from the work group's memory (abzaWorldFogShare), else from the buffer
#ifdef ABZA_VL_PASS
    shared vec4 abzaWFShared[8 * 24];
    #define ABZA_WF_LAYER(texel, style) abzaWFShared[(style) * 24 + (texel)]
#else
    #define ABZA_WF_LAYER(texel, style) abzaFogKeptInfo[((style) + 1) * 24 + (texel)]
#endif

// The info's head, read by abzaWorldFogStart
int abzaWFStyles = 0;
int abzaWFLayers = 0;
float abzaWFClock = 0.0;
float abzaWFLampGlow = 0.0;
vec3 abzaWFTint = vec3(1.0);
vec2 abzaWFCentre = vec2(0.0);
vec4 abzaWFFlowAt = vec4(0.0);
vec2 abzaWFFlowSize = vec2(0.0);
vec4 abzaWFCabinAt = vec4(0.0);
vec4 abzaWFCabinHalf = vec4(0.0);
bool abzaWFOn = false;
bool abzaWFRead = false;
// Extinction times this (ABZA_WF_DENSITY)
float abzaWFDensity = 1.0;
// Rain falls, or the ground is still wet from it: what falls where counts for the layers
bool abzaWFWet = false;

// How far above the ground (plus twice the mist's depth there), and how high in the world, there is fog in any style
vec2 abzaWFHighest = vec2(0.0);

// Of the last point asked for: how the air moves apart from the wind (blocks a second), the weights of the styles (a loop
// over them shifts them along with abzaWorldFogNextStyle), the biomes' tint
vec3 abzaWFFlow = vec3(0.0);
vec4 abzaWFWeights[2] = vec4[2](vec4(0.0), vec4(0.0));
vec3 abzaWFBiome = vec3(1.0);

// The weights from the style after s on, from those from s on
vec4 abzaWorldFogNextStyle(vec4 weights, int s) {
    return s == 3 ? abzaWFWeights[1] : weights.yzww;
}

// Reads the mod's info once; false without the mod, or in a dimension the mod leaves to the pack
bool abzaWorldFogStart() {
    if (!abzaWFRead) {
        abzaWFRead = true;
        abzaWFOn = abzaFogKeptOn();
        if (abzaWFOn) {
            #ifndef ABZA_WF_KEPT_MAP
                abzaNearWidth = abzaFogKeptInfo[0].w;
            #endif
            vec4 weather = abzaFogKeptInfo[1];
            abzaWFStyles = int(weather.x);
            abzaWFClock = weather.y;
            abzaWFWet = max(max(weather.z, wetness), abzaFogKeptInfo[8].x) >= ABZA_WEATHER_LEAST;
            abzaWFLampGlow = weather.w;
            vec4 tint = abzaFogKeptInfo[2];
            abzaWFTint = tint.rgb;
            vec4 map = abzaFogKeptInfo[3];
            abzaWFCentre = map.xy;
            abzaWFLayers = int(map.w);
            abzaWFFlowAt = abzaFogKeptInfo[4];
            vec4 flow = abzaFogKeptInfo[5];
            abzaWFFlowSize = vec2(abzaWFFlowAt.w, flow.z);
            abzaWFHighest = vec2(tint.a, flow.w);
            abzaWFCabinAt = abzaFogKeptInfo[6];
            abzaWFCabinHalf = abzaFogKeptInfo[7];
            abzaWFDensity = ABZA_WF_DENSITY(pow(clamp(1.0 - shadowDirection.y, 0.0, 1.0), 5.0));
        }
    }
    return abzaWFOn;
}

#ifdef ABZA_VL_PASS
    // Each invocation's share of the copy; barrier() before the layers are read
    void abzaWorldFogShare() {
        if (abzaWorldFogStart()) {
            for (int i = int(gl_LocalInvocationIndex); i < abzaWFStyles * 24; i += 64) {
                abzaWFShared[i] = abzaFogKeptInfo[i + 24];
            }
        }
    }
#endif

#ifdef ABZA_WF_KEPT_MAP
    // The kept map's cells around the last point asked for with abzaWorldFogLand
    ivec4 abzaWFCells = ivec4(0);
    vec4 abzaWFCellWeights = vec4(0.0);

    // The ground map at a point: the mist's top at full strength and the ground (world Y), how much fog the place collects,
    // what falls there while it rains (0 to 1)
    vec4 abzaWorldFogLand(vec3 pos) {
        abzaWFCells = abzaFogKeptAt(abzaWorldXZ(pos.xz), abzaWFCellWeights);
        vec4 falls = abzaFogKeptRead(abzaWFCells, abzaWFCellWeights, 0);
        ivec4 cells = abzaWFCells + ABZA_FOG_KEPT_SIDE * ABZA_FOG_KEPT_SIDE;
        vec2 heights = unpackHalf2x16(abzaFogKeptCells[cells.x]) * abzaWFCellWeights.x + unpackHalf2x16(abzaFogKeptCells[cells.y]) * abzaWFCellWeights.y
            + unpackHalf2x16(abzaFogKeptCells[cells.z]) * abzaWFCellWeights.z + unpackHalf2x16(abzaFogKeptCells[cells.w]) * abzaWFCellWeights.w;
        return vec4(heights, falls.w, falls.x);
    }

    // Sets the styles' weights and the biomes' tint at the last point asked for
    void abzaWorldFogStyles(vec3 pos) {
        float fade = clamp((ABZA_WF_MAP_FADE + 400.0 - length(abzaWorldXZ(pos.xz) - abzaWFCentre)) / 400.0, 0.0, 1.0) * ABZA_FOG_KEPT_WEIGHT;
        abzaWFWeights[0] = abzaFogKeptRead(abzaWFCells, abzaWFCellWeights, 2) * fade;
        abzaWFWeights[1] = abzaWFStyles > 4 ? abzaFogKeptRead(abzaWFCells, abzaWFCellWeights, 3) * fade : vec4(0.0);
        abzaWFBiome = abzaFogKeptRead(abzaWFCells, abzaWFCellWeights, 4).rgb;
    }
#else
    vec4 abzaWorldFogLand(vec3 pos) {
        vec2 coord = abzaWorldXZ(pos.xz) / ABZA_WF_MAP_BLOCKS;
        vec4 land = textureLod(scFogMap, vec3(coord, 0.1), 0.0);
        land.w = 0.0;
        if (abzaWFWet) {
            vec2 reach = vec2(ABZA_FOG_MAP_REACH / ABZA_WF_MAP_BLOCKS);
            vec2 centre = abzaWFCentre / ABZA_WF_MAP_BLOCKS;
            land.w = textureLod(scFogMap, vec3(centre + clamp(coord - centre, -reach, reach), 0.9), 0.0).r;
        }
        return land;
    }

    void abzaWorldFogStyles(vec3 pos) {
        vec2 world = abzaWorldXZ(pos.xz);
        vec2 coord = world / ABZA_WF_MAP_BLOCKS;
        float fade = clamp((ABZA_WF_MAP_FADE + 400.0 - length(world - abzaWFCentre)) / 400.0, 0.0, 1.0);
        abzaWFWeights[0] = textureLod(scFogMap, vec3(coord, 0.3), 0.0) * fade;
        abzaWFWeights[1] = abzaWFStyles > 4 ? textureLod(scFogMap, vec3(coord, 0.5), 0.0) * fade : vec4(0.0);
        abzaWFBiome = textureLod(scFogMap, vec3(coord, 0.7), 0.0).rgb;
    }
#endif

// The near field at a point: sky light, lamp light, outside air (0 to 1), and in w the share it answers. Where the flow is
// kept, the outside air is the fog it carries; abzaWFAir has the plain outside air.
float abzaWFAir = 1.0;

#ifndef ABZA_WF_KEPT_MAP
vec4 abzaWorldFogNear(vec3 pos) {
    abzaWFFlow = vec3(0.0);
    abzaWFAir = 1.0;
    vec3 away = abs(pos);
    float share = clamp((abzaNearReach() - max(away.x, max(away.y, away.z))) / ABZA_WF_NEAR_FADE, 0.0, 1.0);
    if (share <= 0.0) {
        return vec4(1.0, 0.0, 1.0, 0.0);
    }
    vec4 field = textureLod(scFogNear, abzaNearCoord(pos), 0.0);
    vec3 place = field.a > 0.02 ? field.rgb / field.a : vec3(0.0);
    abzaWFAir = place.z;
    #ifdef ABZA_WF_FLOW
        if (abzaWFFlowAt.w > 0.0 && field.a > 0.02) {
            vec3 window = abzaWFFlowSize.xyx;
            vec3 cell = vec3(cameraPositionInt - ivec3(abzaWFFlowAt.xyz)) + cameraPositionFract + pos;
            vec3 rim = min(cell, window - cell);
            float carried = clamp((min(rim.x, min(rim.y, rim.z)) - 1.0) / 7.0, 0.0, 1.0);
            if (carried > 0.0) {
                vec4 flow = textureLod(scFogFlow, cell / window, 0.0) / field.a;
                place.z = mix(place.z, flow.w * ABZA_WF_GUSTS, carried);
                abzaWFFlow = flow.xyz * carried * clamp((length(flow.xyz) - ABZA_WF_CARRY_FROM) / (ABZA_WF_CARRY_FULL - ABZA_WF_CARRY_FROM), 0.0, 1.0);
            }
        }
    #endif
    return vec4(place, share);
}
#endif

// How much a point past the near field counts as outside: 1 above the ground, 0 from 8 blocks under it
float abzaWorldFogOutside(vec3 pos, float ground) {
    return clamp((pos.y + cameraPosition.y - ground) * 0.125 + 1.0, 0.0, 1.0);
}

// Whether a surface with this sky light lies in the open: not a cave's or a closed room's
float abzaWorldFogOpenEnd(float endLight) {
    return smoothstep(0.05, 0.35, endLight);
}

// The light and air of a place: sky light, lamp light, outside air for the fog, outside air for rain and haze. Past the near
// field a point above the ground is outside, and the last blocks before a surface (toEnd blocks away) take that surface's
// sky light, more of them before a dark one: the inside of a cave. Within the mod's rain cover (256 blocks) the points under
// the roof or rock in front of a dark surface are known, and take the guess's place. Rain and haze only tell a dark surface
// from one in the open, whatever shade it lies in: else its outline would show in them.
#ifndef ABZA_WF_KEPT_MAP
    // Whether the mod writes the rain cover, -1 before it is asked for
    int abzaWFCover = -1;
#endif

vec4 abzaWorldFogPlace(vec3 pos, float ground, float endLight, float toEnd) {
    #ifdef ABZA_WF_KEPT_MAP
        const float share = 0.0;
        const vec4 near = vec4(0.0);
    #else
        vec4 near = abzaWorldFogNear(pos);
        float share = near.w;
        near.w = abzaWFAir;
        if (share >= 1.0) {
            return near;
        }
    #endif
    float outside = abzaWorldFogOutside(pos, ground);
    float open = abzaWorldFogOpenEnd(endLight);
    float air = mix(max(outside, open), outside, clamp(toEnd / ABZA_WF_OPEN_END, 0.0, 1.0)) * mix(open, 1.0, clamp(toEnd / (32.0 - 20.0 * open), 0.0, 1.0));
    float light = mix(endLight, 1.0, clamp(toEnd / (32.0 - 20.0 * endLight), 0.0, 1.0));
    #ifndef ABZA_WF_KEPT_MAP
        float dark = 1.0 - smoothstep(0.15, 0.4, endLight);
        if (dark > 0.0) {
            if (abzaWFCover < 0) {
                abzaWFCover = int(abzaRainCoverReady());
            }
            float uncovered = abzaWFCover == 1 && max(abs(pos.x), abs(pos.z)) < 250.0
                ? abzaRainColumnOpen(ivec2(floor(pos.xz + cameraPositionFract.xz)) + cameraPositionInt.xz, pos.y + cameraPosition.y, -1.0) : -1.0;
            if (uncovered >= 0.0) {
                light = mix(light, mix(endLight, 1.0, uncovered), dark);
                air = mix(air, outside * uncovered, dark);
            }
        }
    #endif
    outside *= light;
    return mix(vec4(outside, 0.0, outside, air), near, share);
}

// Two smooth noises over the ground at once, a cell of each a unit of p; they repeat after 64
vec2 abzaWorldFogBanks(vec2 p) {
    vec2 whole = floor(p);
    vec2 part = p - whole;
    return textureLod(noisetex, (whole + part * part * (3.0 - 2.0 * part) + 0.5) / 64.0, 0.0).yz;
}

// The shape of a layer's fog at a point of its drift, 0 to 1 and 0.5 on the mean: bodies about size blocks across and the
// billows and wisps on them, each left out where stepLength passes over it. stir: how much stronger the smaller ones are
float abzaWorldFogShape(vec3 drift, float size, float stepLength, float stir) {
    // (turned, so that the noise's cells don't show along the world's axes, by thirds: ABZA_WF_REPEAT billows along x or z
    // move each noise by a whole number of its repeats)
    vec3 coord = mat3(2.0, 2.0, -1.0, -1.0, 2.0, 2.0, 2.0, -1.0, 2.0) * drift / (size * 192.0);
    vec3 shares = vec3(0.56, 0.3 * stir, 0.14 * stir) * clamp(2.0 - stepLength / size * vec3(0.8, 1.9, 4.5), 0.0, 1.0);
    vec3 noise = vec3(smooth3DNoise(coord), smooth3DNoise(coord * 2.5 + 0.31), smooth3DNoise(coord * 5.5 + 0.67));
    return 0.5 + dot(noise - 0.5, shares) * ABZA_WF_CONTRAST;
}

// World Y over which there is no fog of any style at a point of the land (abzaWorldFogLand)
float abzaWorldFogTop(vec4 land) {
    return max(land.y + abzaWFHighest.x + 2.0 * (land.x - land.y), abzaWFHighest.y);
}

// 0 to 1, another in each sample of a march: which of the flow's two sets of billows it takes
float abzaWFPick = 0.5;

// A point of a layer's drift carried along by the flow; stir: how much stronger billows get where it moves the air
vec3 abzaWorldFogCarried(vec3 drift, out float stir) {
    stir = 1.0;
    #ifdef ABZA_WF_FLOW
        float speed = length(abzaWFFlow);
        if (speed > 0.01) {
            stir += ABZA_WF_STIR * clamp(speed / ABZA_WF_STIR_FULL, 0.0, 1.0);
            // Each set by its weight's share of the samples: the march's history blends them
            float phase = fract(abzaWFClock / ABZA_WF_CARRY);
            phase = abzaWFPick < 1.0 - abs(2.0 * phase - 1.0) ? phase : fract(phase + 0.5);
            float carry = (phase - 0.5) * ABZA_WF_CARRY * min(1.0, ABZA_WF_CARRY_MOST / (speed * 0.5 * ABZA_WF_CARRY));
            drift -= abzaWFFlow * carry;
        }
    #endif
    return drift;
}

// A layer's values at a point of the land, in a style of this weight: its extinction per block (x) and, for a hollow, the
// fog's depth there in blocks (y). lies: the layer's first texel (what its height counts from, how it gathers and how far
// from its middle it reaches, packed; height or the share of the hour where it rains; half its thickness; extinction where
// it stays dry); wet: its extinction where it rains, never less, the same in dry weather
vec2 abzaWorldFogLayer(vec4 lies, float wet, vec4 land, float weight) {
    int packed_ = int(lies.x);
    float extinction = abzaWFWet ? mix(lies.w, wet, land.w) : lies.w;
    float share = abzaWFWet ? lies.y * extinction / max(wet, 1e-6) : lies.y;
    extinction *= abzaWFDensity * weight * mix(1.0, land.z, float(packed_ >> 2 & 31) / 31.0);
    return vec2(extinction, max((land.x - land.y) * lies.z * (0.4 + 0.6 * share), 2.0));
}

// The fog at a point of the land (abzaWorldFogLand, just asked for there) that outside air reaches (air): its colour times
// its extinction (rgb) and its extinction (a), per block. stepLength: the stretch of the ray the point stands for, in blocks,
// and rise how much of it goes up or down; layers and billows smaller than that are evened out. over: the optical depth
// straight up through the layers above.
vec4 abzaWorldFogDensity(vec3 pos, vec4 land, float air, float stepLength, float rise, out float over) {
    vec4 fog = vec4(0.0);
    over = 0.0;
    float worldY = pos.y + cameraPosition.y;
    if (abzaWFLayers == 0 || air < 0.01 || worldY > abzaWorldFogTop(land) + 0.5 * rise) {
        return fog;
    }
    abzaWorldFogStyles(pos);
    vec4 weights = abzaWFWeights[0];
    // Where the wisps of the densest layer here are read: its drift over their size, of which a whole number makes a billow
    vec3 wispsAt = vec3(0.0);
    float densest = 0.0;
    for (int s = 0; s < abzaWFStyles; s++) {
        float weight = weights.x;
        weights = abzaWorldFogNextStyle(weights, s);
        if (weight < 0.005) {
            continue;
        }
        for (int l = 0; l < abzaWFLayers; l++) {
            vec4 lies = ABZA_WF_LAYER(l * 4, s);
            if (lies.x == 0.0) {
                break;
            }
            int packed_ = int(lies.x);
            bool hollows = (packed_ & 3) == ABZA_WF_FROM_HOLLOWS;
            vec4 wet = ABZA_WF_LAYER(l * 4 + 1, s);
            vec2 values = abzaWorldFogLayer(lies, wet.w, land, weight);
            float extinction = values.x;
            float depth = values.y;
            // How high over its middle, or over the ground in a hollow, the point is
            float middle = (packed_ & 3) == ABZA_WF_FROM_LAND ? land.y + lies.y : lies.y;
            float high = worldY - (hollows ? land.y : middle);
            if (!hollows) {
                over += extinction * 0.45 * lies.z * clamp(1.0 - high / (lies.z * ABZA_WF_MASS), 0.0, 2.0);
            }
            extinction *= air * air;
            float reach = float(packed_ >> 7) + 0.5 * rise;
            if (extinction < 1e-5 || (hollows ? high - 1.9 * depth : abs(high)) > reach) {
                continue;
            }
            // (patches, swell, size, soft); (drift x, drift z, number, wind)
            vec4 form = ABZA_WF_LAYER(l * 4 + 2, s);
            vec4 drifts = ABZA_WF_LAYER(l * 4 + 3, s);
            vec2 place = abzaCameraWithin(ABZA_WF_REPEAT * form.z) + pos.xz - drifts.xy;
            vec3 drift = vec3(place.x, worldY, place.y) + drifts.z * vec3(37.0, 211.0, 91.0);
            float stir;
            drift = abzaWorldFogCarried(drift, stir);
            vec2 banks = abzaWorldFogBanks(drift.xz / (form.z * 6.0));
            float lift = (banks.x - 0.5) * 2.0;
            // How far inside the layer's reach the point is: 1 in its middle or on a hollow's ground, 0 at its end
            float inside;
            float thin = 1.0;
            if (hollows) {
                depth = max(1.9 * depth + lift * form.y, 2.0) + 0.5 * rise;
                inside = 1.0 - high / depth;
            }
            else {
                float tall = lies.z * ABZA_WF_SPREAD + 0.5 * rise;
                thin = lies.z * ABZA_WF_SPREAD / tall;
                inside = 1.0 - pow2((high - lift * (form.y + ABZA_WF_LIFT * lies.z)) / tall);
            }
            float shape = abzaWorldFogShape(drift, form.z, stepLength, stir);
            float least = 0.2 + 0.4 * form.x + (0.5 - banks.y) * 0.5 - (hollows ? 0.25 : 0.0);
            inside = max(inside, 0.0);
            float density = smoothstep(least, least + 0.3 + 0.4 * form.w, shape - 0.55 * (1.0 - inside)) * smoothstep(0.0, 0.35, inside);
            density = mix(density, 1.0, ABZA_WF_BETWEEN * inside * (1.0 - form.x)) * thin;
            extinction *= density;
            fog += vec4(wet.rgb * abzaWFBiome, 1.0) * extinction;
            if (extinction > densest) {
                densest = extinction;
                wispsAt = drift * max(floor(form.z / ABZA_WF_WISP_SIZE + 0.5), 1.0) / form.z;
            }
        }
    }
    // Close to the eyes wisps a few blocks across, so one sees the fog pass by
    float wisps = clamp((ABZA_WF_WISPS_END - length(pos)) / (ABZA_WF_WISPS_END - ABZA_WF_WISPS_FULL), 0.0, 1.0);
    if (wisps > 0.0 && densest > 0.0) {
        vec3 coord = wispsAt / 64.0;
        float fine = 0.7 * smooth3DNoise(coord) + 0.3 * smooth3DNoise(coord * 2.5);
        fog *= mix(1.0, 0.25 + 2.6 * smoothstep(0.35, 0.7, fine), wisps);
    }
    return fog;
}

// The stretch of a view ray (blocks from the camera, x to y) inside a closed vehicle's cabin, where there is no fog
vec2 abzaWorldFogCabin(vec3 origin, vec3 worldDir) {
    if (abzaWFCabinHalf.w < 0.5) {
        return vec2(0.0);
    }
    // Into the cabin's own axes, as an ellipsoid of its half sizes; length runs the way it faces
    float s = sin(abzaWFCabinAt.w);
    float c = cos(abzaWFCabinAt.w);
    vec3 from = origin - abzaWFCabinAt.xyz;
    vec3 start = vec3(from.x * c + from.z * s, from.y, from.z * c - from.x * s) / abzaWFCabinHalf.xyz;
    vec3 dir = vec3(worldDir.x * c + worldDir.z * s, worldDir.y, worldDir.z * c - worldDir.x * s) / abzaWFCabinHalf.xyz;
    float a = dot(dir, dir);
    float b = dot(start, dir);
    float root = b * b - a * (dot(start, start) - 1.0);
    return root <= 0.0 ? vec2(0.0) : max((vec2(-1.0, 1.0) * sqrt(root) - b) / a, 0.0);
}

// The mean outside air along a ray from start (0 to 1), for the light of the air's haze and the planets' fog: where the ray
// passes, not where the camera stands, and not behind glass. endLight: the sky light of the surface it ends on. The near
// field answers for the blocks of the ray that lie within it for certain; with ABZA_WF_KEPT_MAP air, what reaches the
// start, stands for the first ones.
float abzaWorldFogOpenAir(vec3 start, vec3 worldDir, float rayLength, float endLight, float air) {
    float open = abzaWorldFogOpenEnd(endLight);
    float sum = 0.0;
    #ifdef ABZA_WF_KEPT_MAP
        float nearLength = min(rayLength, 12.0);
        sum = air * 6.0;
    #else
        vec3 away = abs(start);
        float nearLength = min(rayLength, abzaNearReach() - max(ABZA_WF_NEAR_FADE, max(away.x, max(away.y, away.z))));
        if (nearLength > 0.0) {
            vec3 coord = abzaNearCoord(start);
            vec3 along = abzaNearCoord(start + worldDir * nearLength) - coord;
            for (int i = 0; i < 6; i++) {
                sum += abzaNearOutside(coord + along * (float(i) + 0.5) / 6.0);
            }
        }
        else {
            nearLength = 0.0;
        }
    #endif
    // Past the near field: outside as far as the ray is above the ground, but for the last blocks before the surface
    float past = rayLength - nearLength;
    if (past <= 0.0) {
        return sum / 6.0;
    }
    vec3 leaves = start + worldDir * nearLength;
    vec3 ends = start + worldDir * min(rayLength, 1500.0);
    float outside = 0.5 * (abzaWorldFogOutside(leaves, abzaWorldFogLand(leaves).y) + max(abzaWorldFogOutside(ends, abzaWorldFogLand(ends).y), open));
    return (sum / 6.0 * nearLength + (past - min(past, 12.0) * 0.5 * (1.0 - open)) * outside) / rayLength;
}

#endif

#endif
