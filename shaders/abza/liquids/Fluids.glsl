//
//  ABZA Shader: liquids. Lava's molten look (crust plates drifting on glowing cracks, in blackbody colours), and modded
//  liquids from Shaders Companion's fluid table (the mod's API.md, "Fluid table"): which liquid each modded
//  liquid block is (block ids 9472 plus its slot), each liquid's look, and which liquid the camera is in or last left.
//

#ifndef ABZA_FLUIDS_GLSL
#define ABZA_FLUIDS_GLSL

#include "/abza/CompanionLink.glsl"

#define ABZA_FLUID_ID_BASE 9472
#define ABZA_FLUID_LOOK_WATER 0
#define ABZA_FLUID_LOOK_MOLTEN 1
#define ABZA_FLUID_LOOK_THICK 2

// A liquid's look from the table; colours linear
struct AbzaLiquid {
    vec3 tint;
    float opacity;
    vec3 fog;
    float sight;
    float glow;
    float heat;
    float viscosity;
    float waves;
    int look;
    bool drops;
};

#ifdef COMPANION_FLUIDS
    uniform sampler2D scFluids;

    // True when the mod writes the table (without it, Oculus binds the 16 x 16 missing texture)
    bool abzaFluidsReady() {
        return textureSize(scFluids, 0) == ivec2(256, 32) && abzaLinked(texelFetch(scFluids, ivec2(0, 0), 0).xy, ABZA_SC_MAGIC, ABZA_SC_FLUIDS_PROTOCOL);
    }

    AbzaLiquid abzaLiquid(int slot) {
        vec4 colour = texelFetch(scFluids, ivec2(slot, 1), 0);
        vec4 fog = texelFetch(scFluids, ivec2(slot, 2), 0);
        vec4 body = texelFetch(scFluids, ivec2(slot, 3), 0);
        vec4 kind = texelFetch(scFluids, ivec2(slot, 4), 0);
        return AbzaLiquid(colour.rgb, colour.a, fog.rgb, max(fog.a, 0.1), body.x, body.y, max(body.z, 0.01), body.w, int(kind.x + 0.5), kind.y > 0.5);
    }

    // The modded liquid the camera is in (its slot); 0 in air, water and lava, and without the mod. Whatever
    // isEyeInWater says: it is 1 or 2 in modded liquids tagged as water or lava too
    int abzaEyeLiquidSlot() {
        if (!abzaFluidsReady()) {
            return 0;
        }
        int slot = int(texelFetch(scFluids, ivec2(1, 0), 0).x + 0.5);
        return slot > 2 ? slot : 0;
    }
#endif

// A modded liquid's slot from its block id (slots 1 and 2 are water and lava, which keep the pack's own ids); 0 for
// every other block
int abzaLiquidSlotOf(int id) {
    #ifdef COMPANION_FLUIDS
        return id > ABZA_FLUID_ID_BASE + 2 && id < ABZA_FLUID_ID_BASE + 256 ? id - ABZA_FLUID_ID_BASE : 0;
    #else
        return 0;
    #endif
}

// Colour of a body glowing at a temperature in kelvin, linear, brightest channel 1. The temperature is scaled up so
// molten rock at 1100 to 1300 kelvin shows the orange it looks to the eye
vec3 abzaBlackbody(float kelvin) {
    float t = clamp(kelvin * 1.6, 500.0, 6600.0) / 100.0;
    float g = clamp(0.3900815788 * log(t) - 0.6318414438, 0.0, 1.0);
    float b = t <= 19.0 ? 0.0 : clamp(0.5432067891 * log(t - 10.0) - 1.1962540891, 0.0, 1.0);
    return pow(vec3(1.0, g, b), vec3(2.2));
}

vec2 abzaCellHash(vec2 cell) {
    uvec2 q = uvec2(ivec2(cell) + 32768);
    q = q * 1664525u + 1013904223u;
    q.x += q.y * 1664525u;
    q.y += q.x * 1664525u;
    q ^= q >> 16u;
    q.x += q.y * 1664525u;
    q.y += q.x * 1664525u;
    q ^= q >> 16u;
    return vec2(q) * (1.0 / 4294967296.0);
}

// Moving cells: distance to the nearest and second-nearest feature point, and the nearest one's two hashes
vec4 abzaCells(vec2 p, float time) {
    vec2 base = floor(p);
    vec2 f = p - base;
    float d1 = 8.0;
    float d2 = 8.0;
    vec2 nearest = vec2(0.0);
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            vec2 offset = vec2(x, y);
            vec2 h = abzaCellHash(base + offset);
            vec2 point = offset + 0.5 + 0.35 * sin(time * (0.5 + 0.5 * h) + 6.2831853 * h.yx);
            vec2 d = point - f;
            float dist = dot(d, d);
            if (dist < d1) {
                d2 = d1;
                d1 = dist;
                nearest = h;
            }
            else if (dist < d2) {
                d2 = dist;
            }
        }
    }
    return vec4(sqrt(d1), sqrt(d2), nearest);
}

// A molten surface at a point (p: blocks along the surface, the second axis downstream; footprint: the blocks a pixel
// covers there): heat (0 crust, 1 molten) in x, the surface's slope in yz. crust is the share of plates that have a
// crust; detail adds the texture's own pattern to the molten parts
vec3 abzaMoltenSurface(vec2 p, float time, float crust, float detail, float footprint) {
    p.y -= time * 0.12;
    vec2 warp = vec2(sin(p.y * 1.7 + time * 0.31), cos(p.x * 1.3 - time * 0.27)) * 0.25;
    vec4 plates = abzaCells(p * 0.7 + warp, time * 0.5);
    vec4 cracks = abzaCells(p * 2.3 - warp * 2.0 + 17.0, time * 0.8);
    // Edges at least about a pixel and a half wide; cracks too fine for that fade instead of flickering
    float plateWidth = max(0.22, footprint * 0.7 * 1.5);
    float crackWidth = max(0.09, footprint * 2.3 * 1.5);
    float plateEdge = 1.0 - smoothstep(0.0, plateWidth, plates.y - plates.x);
    float fineCrack = (1.0 - smoothstep(0.0, crackWidth, cracks.y - cracks.x)) * (0.09 / crackWidth);
    // A crusted plate is dark but glows along its edge and through fine cracks; an open plate is molten through
    float crusted = step(plates.z, crust);
    float moltenHeat = 0.7 + 0.3 * detail;
    float crustHeat = max(plateEdge, 0.55 * fineCrack * smoothstep(0.1, 0.5, plates.x)) * (0.6 + 0.4 * detail);
    float heat = mix(moltenHeat, crustHeat, crusted);
    // Crust plates tilt a little each; molten parts swell slowly
    vec2 slope = crusted * (plates.zw - 0.5) * 0.25 * (1.0 - plateEdge);
    slope += (1.0 - crusted) * 0.08 * vec2(sin(p.x * 2.1 + time * 0.7), cos(p.y * 1.9 - time * 0.6));
    return vec3(heat, slope);
}

float abzaLiquidNoise(vec2 p) {
    return textureLod(noisetex, p * (1.0 / 64.0), 0.0).x;
}

// Slow waves on a liquid's surface (p in blocks, footprint the blocks a pixel covers): the slope, for the waves' height
// in blocks and speed in blocks a second. The noise has no smaller copies, so each octave fades out before its texels
// get smaller than a pixel
vec2 abzaLiquidSlope(vec2 p, float time, float height, float speed, float footprint) {
    const float e = 0.5;
    vec2 slope = vec2(0.0);
    float fadeA = 1.0 - smoothstep(0.25, 0.5, footprint * 3.0);
    if (fadeA > 0.0) {
        vec2 a = p * 3.0 + vec2(1.0, 0.7) * time * speed * 3.0;
        slope += vec2(abzaLiquidNoise(a + vec2(e, 0.0)) - abzaLiquidNoise(a - vec2(e, 0.0)), abzaLiquidNoise(a + vec2(0.0, e)) - abzaLiquidNoise(a - vec2(0.0, e))) * 3.0 * fadeA;
    }
    float fadeB = 1.0 - smoothstep(0.25, 0.5, footprint * 7.0);
    if (fadeB > 0.0) {
        vec2 b = p * 7.0 + vec2(-0.8, 1.1) * time * speed * 7.0 + 13.0;
        slope += vec2(abzaLiquidNoise(b + vec2(e, 0.0)) - abzaLiquidNoise(b - vec2(e, 0.0)), abzaLiquidNoise(b + vec2(0.0, e)) - abzaLiquidNoise(b - vec2(0.0, e))) * 7.0 * 0.35 * fadeB;
    }
    return slope * height;
}

// Whether a liquid's surface counts as level, and not as a fall. Flowing liquid's quads slope and bend between their two
// triangles, so every one that faces up or down more than sideways does
bool abzaLiquidLevel(vec3 faceNormal) {
    return abs(faceNormal.y) > 0.5;
}

// A liquid's own surface frame in world space: x and y along the surface (y downstream on a fall), and its normal. Level ones
// all have world x and z and face straight up or down, so neighbouring quads and triangles meet without a seam in pattern or
// shading; falls take their face's horizontal axis, with y pointing down
mat3 abzaLiquidFrame(vec3 faceNormal) {
    if (abzaLiquidLevel(faceNormal)) {
        return mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, 0.0, 1.0), vec3(0.0, sign(faceNormal.y), 0.0));
    }
    vec3 facing = normalize(vec3(faceNormal.x, 0.0, faceNormal.z) + vec3(1e-6, 0.0, 0.0));
    return mat3(normalize(cross(vec3(0.0, 1.0, 0.0), facing)), vec3(0.0, -1.0, 0.0), facing);
}

// A surface slope in a liquid's frame, as a normal in the quad's tangent space (worldTbn: the quad's tangent frame in
// world space), for the gbuffers programs to turn back with their own frame
vec3 abzaLiquidTangentNormal(mat3 frame, vec2 slope, mat3 worldTbn) {
    vec3 normal = normalize(frame[2] - frame[0] * slope.x - frame[1] * slope.y);
    return normalize(vec3(dot(normal, worldTbn[0]), dot(normal, worldTbn[1]), dot(normal, worldTbn[2])));
}

// Whether a block looks molten (Molten lava): lava (8195), and modded liquids the fluid table calls molten. Gives its
// temperature (kelvin), tint, the time its pattern moves by and its share of crust plates
bool abzaMoltenLiquid(int material, out float heatK, out vec3 tint, out float time, out float crust) {
    heatK = 0.0;
    tint = vec3(1.0);
    time = frameTimeCounter;
    crust = 0.0;
    #ifdef LAVA_LOOK
        if (material == 8195) {
            heatK = LAVA_HEAT;
            tint = vec3(LAVA_TINT_R, LAVA_TINT_G, LAVA_TINT_B);
            time *= LAVA_FLOW_SPEED;
            crust = LAVA_CRUST;
            return true;
        }
        #ifdef COMPANION_FLUIDS
            int slot = abzaLiquidSlotOf(material);
            if (slot > 0 && abzaFluidsReady()) {
                AbzaLiquid liquid = abzaLiquid(slot);
                if (liquid.look == ABZA_FLUID_LOOK_MOLTEN) {
                    heatK = max(liquid.heat, 700.0);
                    // Half way to the liquid's own hue
                    tint = mix(vec3(1.0), liquid.tint / max(max(liquid.tint.r, liquid.tint.g), max(liquid.tint.b, 1e-3)), 0.5);
                    // Lava (6 times as thick as water) moves at the menu's speed; thicker liquids slower
                    time *= LAVA_FLOW_SPEED * 6.0 / max(liquid.viscosity, 0.5);
                    crust = LAVA_CRUST;
                    return true;
                }
            }
        #endif
    #endif
    return false;
}

// A molten surface's look at p in its frame (abzaLiquidFrame; level: not a fall): albedo (encoded), emission,
// smoothness and the surface's slope. detail is the texture's own pattern (0.5 where there is none)
struct AbzaMolten {
    vec3 albedo;
    float emissive;
    float smoothness;
    vec2 slope;
};

AbzaMolten abzaMoltenLook(vec2 p, bool level, float time, float heatK, vec3 tint, float crust, float detail, float footprint) {
    // Falling molten liquid has no crust, and its pattern streaks along the fall
    if (!level) {
        crust = 0.0;
        p.y *= 0.35;
    }
    vec3 surface = abzaMoltenSurface(p, time, crust, detail, footprint);
    float heat = surface.x;
    float kelvin = mix(600.0, heatK, heat);
    vec3 glow = abzaBlackbody(kelvin) * tint;
    // Light radiated goes with the fourth power of the temperature; the brightest part sets the scale
    float radiance = pow(kelvin / heatK, 4.0);
    vec3 crustColour = vec3(0.045, 0.04, 0.038) * (0.7 + 0.6 * detail);
    AbzaMolten molten;
    molten.albedo = pow(clamp(mix(crustColour, glow, smoothstep(0.05, 0.4, heat)), 0.0, 1.0), vec3(1.0 / 2.2));
    molten.emissive = clamp(radiance * 0.65, 0.0, 1.0);
    // A sheen of the sun and sky, below 0.5 where traced reflections start
    molten.smoothness = mix(0.3, 0.45, heat);
    molten.slope = surface.yz;
    return molten;
}

// Surfaces: gbuffers programs only (ABZA_LIQUID_SURFACES, after libs/GbufferData.glsl)
#ifdef ABZA_LIQUID_SURFACES
// A modded liquid drawn as water (slot 0: water itself, left as it is): its colour, and waves as high as its waves
// setting and thickness give
void abzaLiquidWater(inout GbufferData rawData, int slot) {
    #ifdef COMPANION_FLUIDS
        if (slot > 0) {
            AbzaLiquid liquid = abzaLiquid(slot);
            rawData.albedo.rgb = pow(clamp(liquid.tint, 0.0, 1.0), vec3(1.0 / 2.2));
            rawData.normal = normalize(vec3(rawData.normal.xy * liquid.waves / sqrt(liquid.viscosity), rawData.normal.z));
        }
    #endif
}

// The surface of a liquid drawn as terrain or as a translucent: lava (8195) with the molten look, and modded liquids
// from the fluid table. Sets the albedo (encoded), emission and smoothness; returns the surface's tangent-space normal
// in xyz and 1 in w for a liquid it shaped (0: leave the surface as it is). worldTbn: the tangent frame in world space
vec4 abzaLiquidSurface(inout GbufferData rawData, int material, vec3 worldPos, mat3 worldTbn, vec2 texcoord) {
    mat3 frame = abzaLiquidFrame(worldTbn[2]);
    bool level = abzaLiquidLevel(worldTbn[2]);
    vec2 p = vec2(dot(worldPos, frame[0]), dot(worldPos, frame[1]));
    // The blocks a pixel covers: the material is the same over the quad, so its neighbours take this branch too
    float footprint = max(length(dFdx(p)), length(dFdy(p)));
    float detail = clamp(dot(rawData.albedo.rgb, vec3(0.35, 0.5, 0.15)) / max(dot(textureLod(gtexture, texcoord, 4.0).rgb, vec3(0.35, 0.5, 0.15)), 0.05) - 0.5, 0.0, 1.0);
    float heatK;
    vec3 tint;
    float time;
    float crust;
    if (abzaMoltenLiquid(material, heatK, tint, time, crust)) {
        AbzaMolten molten = abzaMoltenLook(p, level, time, heatK, tint, crust, detail, footprint);
        rawData.albedo.rgb = molten.albedo;
        rawData.emissive = molten.emissive;
        rawData.smoothness = molten.smoothness;
        rawData.metalness = 0.0;
        rawData.porosity = 0.0;
        return vec4(abzaLiquidTangentNormal(frame, molten.slope, worldTbn), 1.0);
    }
    #ifdef COMPANION_FLUIDS
        int slot = abzaLiquidSlotOf(material);
        if (slot > 0 && abzaFluidsReady()) {
            AbzaLiquid liquid = abzaLiquid(slot);
            if (liquid.look == ABZA_FLUID_LOOK_MOLTEN) {
                // Molten lava off: glowing like vanilla lava, in its own texture's colours
                rawData.emissive = max(rawData.emissive, max(liquid.glow, 0.8));
                return vec4(0.0, 0.0, 1.0, 0.0);
            }
            // Thick and clear liquids: the liquid's colour (a little deeper than its texture's average) with the
            // texture's pattern, glossy, with slow waves. Thick ones at 0.8, where an opaque surface's reflection is
            // traced by some of the pixels in turn (abza/reflections/ReflectionRate.glsl)
            bool clear = liquid.look == ABZA_FLUID_LOOK_WATER;
            float pattern = 0.55 + 0.7 * detail;
            rawData.albedo.rgb = pow(clamp(liquid.tint * pattern, 0.0, 1.0), vec3(1.0 / 2.2));
            rawData.emissive = max(rawData.emissive, liquid.glow * (0.6 + 0.4 * detail));
            rawData.smoothness = clear ? 0.95 : 0.8;
            rawData.metalness = 0.0;
            rawData.porosity = 0.0;
            // Thick liquids swell in broad, low waves
            float scale = clear ? 1.0 : 0.5;
            float speed = 0.12 / sqrt(liquid.viscosity);
            float height = (clear ? 0.15 : 0.08) * liquid.waves / sqrt(liquid.viscosity);
            vec2 slope = abzaLiquidSlope(p * scale, frameTimeCounter, height, speed, footprint * scale) * scale;
            return vec4(abzaLiquidTangentNormal(frame, slope, worldTbn), 1.0);
        }
    #endif
    return vec4(0.0, 0.0, 1.0, 0.0);
}
#endif

#endif
