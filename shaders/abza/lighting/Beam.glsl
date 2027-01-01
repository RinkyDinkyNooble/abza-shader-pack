//
//  ABZA Shader: the beams of flashlights and gun lights as suns that move ("Sun-Style Flashlights", ABZA_LAMPS_SUN). Shaders
//  Companion draws a beam's map in the sun's shadow pass, by Shadow.vert and Shadow.frag, and the sun's own filters read it:
//  the texts of abza/lighting/SoftShadow.glsl and SingleShadow.glsl, included here once more with a beam's names for the sun's.
//  A place in a beam's map is written as the sun's code has it: before the "distortion", which is the beam's perspective here,
//  across the beam in shares of 80 blocks (shadowDistance) and along it in shares of ABZA_BEAM_BLOCKS, so every number in that
//  code means the same in blocks. How a lamp's light fades and its edge come from abzaLampAt (abza/lighting/Lamps.glsl, which
//  includes this). ABZA_BEAM_SOFT_PROGRAM: a program that has the screen's depth (colortex6), for the soft filter and the
//  shadows on screen; ABZA_BEAM_SURFACES: one that lights surfaces, by a single sample at least
//

#ifndef ABZA_BEAM_GLSL
#define ABZA_BEAM_GLSL

#ifdef ABZA_BEAM_SOFT_PROGRAM
    #define ABZA_BEAM_SURFACES
#endif

// Blocks per unit of depth in the sun's shadow map: its 256 blocks over the fifth of the range that Shadow.vert gives them
#define ABZA_BEAM_BLOCKS 1280.0
#define ABZA_BEAM_SPAN 80.0

// The beam at hand (abzaBeamStart): the place of its map, the lamp's place relative to the camera and its reach, the way to it from
// the point at hand, in world and in view space, the tangent its map shows, what turns a place into the map's axes, column by
// column, and whether its map is the shadow pass' own, with glass, water and the player's own model
int abzaBeamMap = 0;
// The map what is solid is looked up in: the same, or for plants the one without them (abzaBeamOnPlant); and the depth in it from
// which on there is nothing
int abzaBeamSolidMap = 0;
float abzaBeamNothing = 65534.5 / 65535.0;
vec4 abzaBeamPlace = vec4(0.0);
vec3 abzaBeamToward = vec3(0.0, 1.0, 0.0);
vec3 abzaBeamTowardView = vec3(0.0, 1.0, 0.0);
float abzaBeamTangent = 1.0;
vec3 abzaBeamTurn0 = vec3(0.0);
vec3 abzaBeamTurn1 = vec3(0.0);
vec3 abzaBeamTurn2 = vec3(0.0);
const vec3 abzaBeamTurn3 = vec3(0.0);
bool abzaBeamThrough = false;

void abzaBeamStart(int row, vec3 toLamp) {
    abzaBeamMap = row / 5 - 1;
    abzaBeamSolidMap = abzaBeamMap;
    abzaBeamNothing = 65534.5 / 65535.0;
    abzaBeamPlace = abzaLampsInfo[row];
    abzaBeamToward = toLamp;
    abzaBeamTangent = abzaLampsInfo[row + 4].w;
    vec3 right = abzaLampsInfo[row + 3].xyz * (abzaBeamTangent / ABZA_BEAM_SPAN);
    vec3 up = abzaLampsInfo[row + 4].xyz * (abzaBeamTangent / ABZA_BEAM_SPAN);
    vec3 way = abzaLampsInfo[row + 1].xyz * (10.0 / ABZA_BEAM_BLOCKS);
    abzaBeamTurn0 = vec3(right.x, up.x, way.x);
    abzaBeamTurn1 = vec3(right.y, up.y, way.y);
    abzaBeamTurn2 = vec3(right.z, up.z, way.z);
    abzaBeamThrough = abzaLampsInfo[1].y > 0.5;
}

#ifdef ABZA_LAMPS_GROUND
    // The surface at hand is a plant, whose shadow lies on the ground: no other plant shades it (after abzaBeamStart). It isn't in
    // its own map, and where that holds nothing around a place the soft filter takes it for one outside the map, without glass and
    // water: so nothing lies at the lamp's reach here, past every plant it lights
    void abzaBeamOnPlant() {
        abzaBeamSolidMap = abzaBeamMap + ABZA_LAMPS_MOST;
        abzaBeamNothing = 2.0;
    }

    bool abzaBeamIsOnPlant() {
        return abzaBeamSolidMap != abzaBeamMap;
    }
#endif

// How many times as large as before the distortion the map shows what lies at this depth
float abzaBeamMagnified(float z) {
    return ABZA_BEAM_SPAN / (max(z, 1e-6) * ABZA_BEAM_BLOCKS * abzaBeamTangent);
}

vec3 abzaBeamCoordNoDistort(vec3 worldPos) {
    vec3 coord = mat3(abzaBeamTurn0, abzaBeamTurn1, abzaBeamTurn2) * (worldPos - abzaBeamPlace.xyz);
    coord.z *= 0.1;
    return coord;
}

vec3 abzaBeamDistort(vec3 coord) {
    return vec3(coord.xy * abzaBeamMagnified(coord.z) * 0.25 + 0.75, coord.z);
}

vec3 abzaBeamCoord(vec3 worldPos) {
    return abzaBeamDistort(abzaBeamCoordNoDistort(worldPos));
}

// A place in the solid quarter, in texels of the beam's map
vec2 abzaBeamTexel(vec2 coord) {
    return (coord - 0.5) * (2.0 * float(ABZA_LAMP_MAP));
}

vec4 abzaBeamWeights(vec2 part) {
    return vec4((1.0 - part.x) * (1.0 - part.y), part.x * (1.0 - part.y), (1.0 - part.x) * part.y, part.x * part.y);
}

// What the shadow samplers and the textures of the sun's map give, for the beam's (abza/lighting/SunLookups.glsl)
float abzaBeamOpen(vec3 coord) {
    vec2 at = abzaBeamTexel(coord.xy) - 0.5;
    ivec2 corner = ivec2(floor(at));
    vec4 there = vec4(
        abzaLampDepth(abzaBeamSolidMap, corner), abzaLampDepth(abzaBeamSolidMap, corner + ivec2(1, 0)),
        abzaLampDepth(abzaBeamSolidMap, corner + ivec2(0, 1)), abzaLampDepth(abzaBeamSolidMap, corner + ivec2(1, 1))
    );
    return dot(step(vec4(coord.z * ABZA_BEAM_BLOCKS / abzaBeamPlace.w), there), abzaBeamWeights(at - floor(at)));
}

float abzaBeamDepth(vec2 coord) {
    float depth = abzaLampDepth(abzaBeamSolidMap, ivec2(floor(abzaBeamTexel(coord))));
    return depth > abzaBeamNothing ? 1.0 : depth * abzaBeamPlace.w / ABZA_BEAM_BLOCKS;
}

// Whether the player's own model stands there
float abzaBeamOwnModelAt(vec2 coord) {
    if (!abzaBeamThrough) {
        return 0.0;
    }
    ivec2 texel = clamp(ivec2(floor(abzaBeamTexel(coord))), ivec2(0), ivec2(ABZA_LAMP_MAP - 1));
    uint pair = abzaLampsDepth[(abzaBeamSolidMap * ABZA_LAMP_MAP + texel.y) * (ABZA_LAMP_MAP / 2) + (texel.x >> 1)];
    return float(((texel.x & 1) == 0 ? pair : pair >> 16) & 1u) < 0.5 ? 1.0 : 0.0;
}

uint abzaBeamThroughAt(ivec2 texel, int water) {
    texel = clamp(texel, ivec2(0), ivec2(ABZA_LAMP_MAP - 1));
    return abzaLampsThrough[((abzaBeamMap * ABZA_LAMP_MAP + texel.y) * ABZA_LAMP_MAP + texel.x) * 2 + water];
}

// The four values around a place in the solid quarter, and their weights
uvec4 abzaBeamThroughAround(vec2 coord, int water, out vec4 weights) {
    vec2 at = abzaBeamTexel(coord) - 0.5;
    ivec2 corner = ivec2(floor(at));
    weights = abzaBeamWeights(at - floor(at));
    return uvec4(
        abzaBeamThroughAt(corner, water), abzaBeamThroughAt(corner + ivec2(1, 0), water), abzaBeamThroughAt(corner + ivec2(0, 1), water), abzaBeamThroughAt(corner + ivec2(1, 1), water)
    );
}

// (coord in the glass' quarter, left of the solid one)
float abzaBeamGlass(vec3 coord) {
    if (!abzaBeamThrough) {
        return 1.0;
    }
    vec4 weights;
    uvec4 values = abzaBeamThroughAround(coord.xy + vec2(0.5, 0.0), 0, weights);
    return dot(step(vec4(coord.z * ABZA_BEAM_BLOCKS / abzaBeamPlace.w), vec4(values & 0xFFFFu) / 65535.0), weights);
}

vec3 abzaBeamGlassColor(vec2 coord) {
    vec4 weights, weightsBlue;
    uvec4 values = abzaBeamThroughAround(coord + vec2(0.5, 0.0), 0, weights) >> 16u;
    uvec4 blue = abzaBeamThroughAround(coord + vec2(0.5, 0.0), 1, weightsBlue) >> 16u;
    return vec3(dot(vec4(values & 0xFFu), weights), dot(vec4(values >> 8u), weights), dot(vec4(blue & 0xFFu), weights)) / 255.0;
}

// The light the water's waves gather, and what the water between its surface and the point swallows. The sun's code takes the way
// through it from the surface's height; a beam comes from any side, so here it is the way along the beam
vec3 abzaBeamCaustic(vec3 waterCoord, vec3 worldPos, vec3 lightDir) {
    vec3 caustic = vec3(1.0);
    #ifdef WATER_CAUSTIC
        if (abzaBeamThrough) {
            vec4 weights;
            uvec4 values = abzaBeamThroughAround(waterCoord.xy + vec2(0.0, 0.5), 1, weights);
            vec4 depths = vec4(values & 0xFFFFu) / 65535.0;
            float along = waterCoord.z * ABZA_BEAM_BLOCKS / abzaBeamPlace.w;
            float waterShadow = dot(step(vec4(along), depths), weights);
            if (waterShadow < 1.0) {
                weights *= vec4(notEqual(values & 0xFFFFu, uvec4(0xFFFFu)));
                weights /= max(dot(weights, vec4(1.0)), 1e-5);
                vec3 fromLamp = worldPos - abzaBeamPlace.xyz;
                float waterDepth = max(1.0 - dot(depths, weights) / max(along, 1e-5), 0.0) * length(fromLamp);
                // A lamp that is in the water itself shines out of it there
                waterDepth *= float(isEyeInWater != 1 || dot(abzaBeamPlace.xyz, abzaBeamPlace.xyz) > 4.0);
                float causticStrength = pow2(dot(vec4(values >> 24u), weights) / 255.0);
                causticStrength = mix(causticStrength * 4.0, 1.0, clamp(exp(-0.3 * waterDepth), 0.0, 1.0));
                caustic = causticStrength * clamp(waterFogAbsorption(waterDepth), 0.0, 1.0);
                caustic = mix(caustic, vec3(1.0), vec3(waterShadow));
            }
        }
    #endif
    return caustic;
}

#ifdef ABZA_BEAM_SURFACES
    #undef ABZA_SHADOW_OPEN
    #undef ABZA_SHADOW_DEPTH
    #undef ABZA_SHADOW_GLASS
    #undef ABZA_SHADOW_GLASS_COLOR
    #undef ABZA_SHADOW_MAGNIFIED
    #undef ABZA_SHADOW_LEAST_BLUR
    #undef ABZA_SHADOW_FADE
    #define ABZA_SHADOW_OPEN(coord) abzaBeamOpen(coord)
    #define ABZA_SHADOW_DEPTH(coord) abzaBeamDepth(coord)
    #define ABZA_SHADOW_GLASS(coord) abzaBeamGlass(coord)
    #define ABZA_SHADOW_GLASS_COLOR(coord) abzaBeamGlassColor(coord)
    #define ABZA_SHADOW_MAGNIFIED(clipLengthInv, coord) abzaBeamMagnified(coord.z)
    // As the sun's right before the player's feet, or a texel of the beam's map
    #define ABZA_SHADOW_LEAST_BLUR(magnified) (0.02 * SHADOW_EDGE_SOFTNESS * ABZA_BEAM_SPAN / min(magnified, distortionStrength / SHADOW_DISTORTION_STRENGTH))
    #define shadowDirection abzaBeamToward
    #define viewShadowDirection abzaBeamTowardView
    #define shadowModelViewProj0 abzaBeamTurn0
    #define shadowModelViewProj1 abzaBeamTurn1
    #define shadowModelViewProj2 abzaBeamTurn2
    #define shadowDistance ABZA_BEAM_SPAN
    #define realShadowMapResolution 2048.0
    #define worldPosToShadowCoordNoDistort abzaBeamCoordNoDistort
    #define distortShadowCoord abzaBeamDistort
    #define worldPosToShadowCoord abzaBeamCoord
    #define waterCaustic abzaBeamCaustic
    #define abzaOwnModelAt abzaBeamOwnModelAt
    #define singleSampleShadow abzaBeamSingleShadow
    #define shadowSpaceSurfaceOffset abzaBeamSurfaceOffset
    #define percentageCloserSoftShadow abzaBeamSoftShadow
    #define screenSpaceShadow abzaBeamScreenShadow
    #include "/abza/lighting/SingleShadow.glsl"
    #ifdef ABZA_BEAM_SOFT_PROGRAM
        #include "/abza/lighting/SoftShadow.glsl"
    #endif
    #undef shadowDirection
    #undef viewShadowDirection
    #undef shadowModelViewProj0
    #undef shadowModelViewProj1
    #undef shadowModelViewProj2
    #undef shadowDistance
    #undef realShadowMapResolution
    #undef worldPosToShadowCoordNoDistort
    #undef distortShadowCoord
    #undef worldPosToShadowCoord
    #undef waterCaustic
    #undef abzaOwnModelAt
    #undef singleSampleShadow
    #undef shadowSpaceSurfaceOffset
    #undef percentageCloserSoftShadow
    #undef screenSpaceShadow

    // The share of a beam's light left by the shadows found on screen, in Deferred11 alone, which says where its pixel is
    // (abzaBeamOnScreen): in view space, and its hand's part of the depth
    bool abzaBeamHasScreen = false;
    vec4 abzaBeamScreenAt = vec4(0.0);

    void abzaBeamOnScreen(vec3 viewPos, float handOffset) {
        abzaBeamHasScreen = true;
        abzaBeamScreenAt = vec4(viewPos, handOffset);
    }

    // A beam's light on an opaque surface, as abzaDirectLight has the sun's: abzaBeamStart comes first. light: abzaLampAt's; pos:
    // relative to the camera; viewDir from the eye and both normals in world space; soft: the soft filter, by this noise
    vec3 abzaBeamLight(
        AbzaMaterial material, vec3 albedo, float porosity, vec3 light, vec3 pos, vec3 geoNormal, vec3 normal, vec3 viewDir, float materialID, bool soft, vec2 noise
    ) {
        vec3 toLamp = abzaBeamToward;
        #if defined ABZA_BEAM_SOFT_PROGRAM && defined ABZA_BEAM_ON_SCREEN
            bool onScreen = abzaBeamHasScreen;
            #ifdef ABZA_LAMPS_GROUND
                // (on screen plants would find each other)
                onScreen = onScreen && !abzaBeamIsOnPlant();
            #endif
            if (onScreen) {
                vec3 viewPos = abzaBeamScreenAt.xyz;
                abzaBeamTowardView = mat3(gbufferModelView) * toLamp;
                vec3 aside = cross(viewPos, abzaBeamTowardView);
                // (none where the lamp lies on the pixel's own ray: there is no way to it on screen)
                if (dot(aside, aside) > 1e-6 * dot(viewPos, viewPos)) {
                    light *= abzaBeamScreenShadow(viewPos, dot(geoNormal, toLamp), inversesqrt(dot(viewPos, viewPos)), porosity, noise, abzaBeamScreenAt.w);
                }
            }
        #endif
        float NdotL = clamp(dot(normal, toLamp), 0.0, 1.0);
        float NdotV = clamp(dot(-viewDir, normal), 0.0, 1.0);
        vec3 diffuse = albedo * abzaDiffuseWeight(material, NdotV);
        vec3 specular = abzaSunHighlight(material, viewDir, toLamp, normal, NdotL, NdotV) +
            abzaSunSheen(viewDir, toLamp, normal, NdotL, NdotV, material.smoothness, material.metalness, materialID);
        vec3 subsurfaceScattering = float(porosity > 64.5 / 255.0) * light * diffuse;
        light *= diffuse + specular;
        bool held = materialID == float(MAT_HAND);
        #if defined ABZA_BEAM_SOFT_PROGRAM && defined ABZA_BEAM_SOFT
            if (soft) {
                float blocks = max(length(pos), distance(pos, abzaBeamPlace.xyz));
                abzaBeamSoftShadow(pos, geoNormal, NdotL, blocks, material.smoothness, porosity, 1.0, 0.0, held, noise, light, subsurfaceScattering);
            }
            else
        #endif
        {
            abzaBeamSingleShadow(pos, geoNormal, NdotL, material.smoothness, porosity, 1.0, 0.0, held, light, subsurfaceScattering);
        }
        return light + subsurfaceScattering * abzaPlantGlow(viewDir, toLamp);
    }

    // The same on what is see-through, as abzaFrontSunlight has the sun's (Composite5): the highlight, and on particles all of it.
    // particle: the colour of one by how opaque it is
    vec3 abzaBeamFrontLight(
        AbzaMaterial material, vec3 particle, bool isParticle, float porosity, vec3 light, vec3 pos, vec3 geoNormal, vec3 normal, vec3 viewDir, float materialID
    ) {
        float NdotL = clamp(dot(normal, abzaBeamToward) + float(isParticle), 0.0, 1.0);
        if (NdotL <= 0.0) {
            return vec3(0.0);
        }
        vec3 shadow = vec3(1.0);
        vec3 subsurfaceScattering = vec3(float(porosity > 64.5 / 255.0));
        abzaBeamSingleShadow(pos, geoNormal, NdotL, material.smoothness, porosity, 1.0, 0.0, materialID == float(MAT_HAND), shadow, subsurfaceScattering);
        float NdotV = clamp(dot(-viewDir, normal), 0.0, 1.0);
        return light * (shadow * (particle + abzaSunHighlight(material, viewDir, abzaBeamToward, normal, NdotL, NdotV)) + subsurfaceScattering * particle);
    }
#endif

// The share of a beam's light that reaches a surface off screen, as abzaSurfaceSunlight looks the sun's up. NdotL: of its normal
float abzaBeamSurfaceShadow(vec3 pos, vec3 normal, float NdotL) {
    vec3 offsetNormal = NdotL < 0.0 ? -normal : normal;
    float normalOffset = (length(pos) * 2e-3 + 2e-2) * (1.0 + sqrt(max(1.0 - abs(NdotL), 0.0))) * 2.0;
    vec3 coord = abzaBeamCoord(pos + offsetNormal * max(normalOffset, 0.05));
    return abzaBeamOpen(coord - vec3(0.0, 0.0, 4e-5));
}

// A beam's light that meets such a surface, as abzaSurfaceLight has the sun's. translucent: 1 on plants
vec3 abzaBeamSurfaceLight(vec3 light, vec3 pos, vec3 normal, float translucent) {
    float NdotL = dot(normal, abzaBeamToward);
    float direct = mix(NdotL, 0.5 + 0.5 * abs(NdotL), translucent);
    return direct > 0.0 ? light * (direct * abzaBeamSurfaceShadow(pos, normal, NdotL)) : vec3(0.0);
}

// The share of a beam's light that reaches a point in the air, coloured by the glass before it and dimmed by water
vec3 abzaBeamAirLight(vec3 pos) {
    vec3 coord = abzaBeamCoord(pos);
    vec3 light = vec3(abzaBeamOpen(coord));
    if (light.x > 0.0) {
        light *= abzaBeamCaustic(coord - vec3(0.0, 0.5, 0.0), pos, abzaBeamToward);
        #ifdef TRANSPARENT_SHADOW
            float glass = abzaBeamGlass(coord - vec3(0.5, 0.0, 0.0));
            if (glass < 1.0) {
                light *= mix(pow2(abzaBeamGlassColor(coord.st - vec2(0.5, 0.0))), vec3(1.0), vec3(glass));
            }
        #endif
    }
    return light;
}

#endif
