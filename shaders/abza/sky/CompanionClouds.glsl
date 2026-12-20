//
//  ABZA Shader: realistic clouds from Shaders Companion's cloud field (the mod's API.md, "Clouds").
//  The mod says where clouds are, of which type and how dense (a climate map from the biomes below, noise volumes), moves
//  them by one wind clocked by the world's time and records what flies through them; this pack marches and lights them
//  with its own sun, sky and atmosphere. The layer lies at the world Y the mod gives, so terrain reaches into it and the
//  camera can be inside it. Points are relative to the camera; heights follow the planet's curve with the camera where
//  libs/Atmosphere.glsl places it (abzaCCHeight). libs/Cloud.glsl calls abzaCompanionCloud and abzaCompanionCloudShadow
//  while abzaCompanionClouds() holds, and draws its own clouds without the mod or in a dimension the mod leaves to the pack.
//

#ifndef ABZA_COMPANION_CLOUDS_GLSL
#define ABZA_COMPANION_CLOUDS_GLSL

// Composite0 (ABZA_NO_COMPANION_CLOUDS) doesn't march these clouds: where a reflection reaches the sky it takes them from
// abza/sky/CloudSky.glsl's image and their shadow from its buffer, and libs/Cloud.glsl's own clouds while the mod doesn't draw
// its clouds
#ifdef COMPANION_CLOUDS
    #if CLOUD_TYPE == 2 && !defined ABZA_NO_COMPANION_CLOUDS
        #define ABZA_COMPANION_CLOUDS
    #endif
#endif

#ifdef ABZA_COMPANION_CLOUDS

#include "/abza/CompanionLink.glsl"

// The mod's textures, bound by resource location in shaders.properties; without the mod Oculus binds Minecraft's 16 x 16
// missing texture, which abzaCompanionClouds() turns down
uniform sampler2D scCloudsInfo;
uniform sampler2D scCloudsMap;
uniform sampler2D scCloudsNoise;
uniform sampler3D scCloudsShape;
uniform sampler3D scCloudsDetail;
uniform sampler3D scCloudsDisturb;

// Clouds thin out to nothing between these distances from the camera (blocks)
#define ABZA_CC_FADE_START 10000.0
#define ABZA_CC_FADE_END 14000.0
// Blocks a pixel of the march spans per block of distance: one of the half-resolution pass
#ifndef ABZA_CC_PIXEL_SPAN
    #define ABZA_CC_PIXEL_SPAN (4.0 * texelSize.y / gbufferProjection[1][1])
#endif
// Extinction per block of cloud at full density toward the camera, before the mod's density scale
#define ABZA_CC_EXTINCTION 0.35
// How steeply a cloud's density rises past its edge (Nubis' coverage remap times this), so its inside is evenly dense
#define ABZA_CC_EDGE 2.0
// The detail volume's erosion at the mod's strength 1 (Nubis' 0.2 to 0.35), of a cloud's density before its cover, and the
// range of the detail's Worley fBm stretched to 0 to 1
#define ABZA_CC_EROSION 0.45
#define ABZA_CC_DETAIL_LOW 0.25
#define ABZA_CC_DETAIL_HIGH 0.75
// The detail volume read at this many times the mod's frequency (a whole number keeps it seamless)
#define ABZA_CC_DETAIL_FREQUENCY 2.0
// The base shape's range (the Perlin-Worley carved by its Worley fBm) stretched to 0 to 1
#define ABZA_CC_SHAPE_LOW 0.5
#define ABZA_CC_SHAPE_HIGH 0.9
// The shape volume's vertical scale against its horizontal one: below 1 its features are taller, so a cloud keeps to one
// column from its base up instead of breaking into blobs at several heights
#define ABZA_CC_SHAPE_VERTICAL 0.6
// How far the coverage noise moves a column's cover around the climate's amount
#define ABZA_CC_COVER_SPREAD 2.0
// The coverage noise's value that leaves a column's cover at the climate's amount
#define ABZA_CC_COVER_MIDDLE 0.57
// The march's texture footprint: at least this share of the step's length (the rest is the pixel's own size)
#define ABZA_CC_FOOTPRINT_STEP 0.15
// Powder: the edges darken where a step this long (blocks) would let most of the light through
#define ABZA_CC_POWDER_LENGTH 20.0
// Extinction per block toward the light at full density (less light scattered forward on its way through the cloud), and
// the multiple-scattering octaves' extinction (a) and contribution (b) per octave (Wrenninge: a <= b)
#define ABZA_CC_LIGHT_EXTINCTION 0.5
#define ABZA_CC_OCTAVE_A 0.35
#define ABZA_CC_OCTAVE_B 0.5
// The sky's light at the layer's base, against 1 at its top
#define ABZA_CC_AMBIENT_BASE 0.45
// The two-lobe phase's share of the light scattered toward the camera, the rest alike in every direction
#define ABZA_CC_PHASE_SHARE 0.6
// The march's near steps: t(u) = (start + ABZA_CC_NEAR) e^(growth u) - ABZA_CC_NEAR, so steps start short at the camera
#define ABZA_CC_NEAR 16.0
// Clouds thin out to nothing between these distances in front of the camera (blocks), so what is right at it (a
// cockpit, the held item) stays clear and no single texel of cloud fills the view
#define ABZA_CC_CLEAR_END 2.0
#define ABZA_CC_CLEAR_START 12.0
// Full detail and no empty-sky steps within this distance of the camera (blocks)
#define ABZA_CC_CLOSE 50.0
// Light taps reach this share of the layer's thickness toward the sun or moon, spread in a cone of this slope
#define ABZA_CC_LIGHT_REACH 0.8
#define ABZA_CC_CONE 0.2
// The climate map is read within this distance of its centre (blocks); farther out the climate at that distance toward
// the point goes on, clear of the texels near the window's edge that may hold columns from its other side
#define ABZA_CC_MAP_REACH 7000.0
// The curl noise's push on the detail at the layer's base, and the tops' lean (blocks)
#define ABZA_CC_CURL 48.0
#define ABZA_CC_SHEAR vec2(40.0, 24.0)
// Cloud shadows: the height in the layer where they read the density (the clouds' cores), the footprint they read it
// with (blocks), and the share of the optical depth that darkens (light scattered forward through a cloud still reaches
// the ground)
#define ABZA_CC_SHADOW_CORE 0.15
#define ABZA_CC_SHADOW_FOOTPRINT 64.0
#define ABZA_CC_SHADOW_DEPTH 0.035
// The footprint the volumetric light's samples read cloud shadows with (blocks) where the world-space fog doesn't march (its
// march reads them with ABZA_CC_SHADOW_FOOTPRINT)
#define ABZA_CC_SHADOW_VL_FOOTPRINT 128.0
// The least light a cloud lets through to the ground
#define ABZA_CC_SHADOW_LEAST 0.15

// Full steps across a ray's span through the layer (a quarter more from inside it) and light taps per sample, as Cloud
// quality sets them (abza/sky/Clouds.glsl)
#define ABZA_CC_STEPS ABZA_CLOUD_STEPS
#define ABZA_CC_LIGHT_TAPS ABZA_CLOUD_LIGHT_TAPS
#define ABZA_CC_MAX_STEPS (ABZA_CC_STEPS * 3 + 24)
#define ABZA_CC_MAX_CLOUDS 6
// The march ends where less than this is left of the background
#define ABZA_CC_OPAQUE 0.03
// Where a full step meets cloud, the cloud's edge is looked for between it and the last clear one by halving the stretch
// ABZA_CLOUD_EDGE_STEPS times; from there the steps start at ABZA_CLOUD_FINE_STEP blocks (a pixel's size where that is
// more) and grow by ABZA_CLOUD_FINE_GROWTH each, up to the full step's length. Clear points whose value is this close to
// cloud are followed by half a step
#define ABZA_CC_NEARLY 0.15
// From farther than this from the layer (blocks) the half-resolution pass marches half its texels each frame, a
// checkerboard (abza/sky/CloudMarch.comp); nearer, where clouds pass the camera too fast to carry over, all of them
#define ABZA_CC_CARRY_DISTANCE 48.0
// The previous frames' share in each texel marched every other frame, less than every frame's 0.9 since the history is
// two frames old
#define ABZA_CC_HISTORY_WEIGHT 0.82
// Texels per side of the mod's textures (clouds protocol 1): the map, the shape and detail volumes, the wakes' volume
#define ABZA_CC_MAP_SIZE 512.0
#define ABZA_CC_SHAPE_SIZE 128.0
#define ABZA_CC_DETAIL_SIZE 32.0
#define ABZA_CC_DISTURB_SIZE vec3(128.0, 64.0, 128.0)

// The info texture's values for this frame, and what follows from them and the camera
struct AbzaCloudField {
    bool on;
    // The layer's base and top relative to the camera's Y, and 1 / its thickness
    float base;
    float top;
    float invThickness;
    // The camera's distance from the planet's centre, and 1 / twice that: a point's height drops by curve times its
    // horizontal distance squared
    float radius;
    float curve;
    // Coverage the dimension adds everywhere; what rain and thunder add where it rains: coverage and thunder's darkening
    float amount;
    vec2 storm;
    // The climate map's storm darkness where it rains now (the mod rounds rain and thunder to quarters there)
    float stormMap;
    // The mod's density scale, the detail's erosion
    float extinction;
    float erosion;
    // Scatter tint and ambient strength; the phase's lobes, the forward lobe's share and the powder's strength
    vec3 tint;
    float ambient;
    float gForward;
    float gBack;
    float forwardShare;
    float powder;
    // Blocks per texture period, and per detail texel
    float noisePeriod;
    float shapePeriod;
    float detailPeriod;
    float mapPeriod;
    float detailTexel;
    // The camera's position within each texture's period (blocks; cloud space for the wind-borne ones, with their drift)
    vec2 noiseOrigin;
    vec2 mapOrigin;
    vec3 shapeOrigin;
    vec3 detailOrigin;
    vec3 disturbOrigin;
    // The camera relative to the map's centre (world space) and to the disturbance window's centre (cloud space)
    vec2 mapCentre;
    vec3 disturbCentre;
    // The disturbance window: its size in blocks and half of it less a texel
    vec3 disturbPeriod;
    vec3 disturbHalf;
    // The mod's clock (seconds, modulo 4096) and the seconds a wake takes to heal
    float clock;
    float heal;
};

// Every field has a value where the mod's clouds are off and nothing is loaded
AbzaCloudField abzaCC = AbzaCloudField(false, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, vec2(0.0), 0.0, 0.0, 0.0, vec3(0.0), 0.0,
    0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, vec2(0.0), vec2(0.0), vec3(0.0), vec3(0.0), vec3(0.0), vec2(0.0),
    vec3(0.0), vec3(0.0), vec3(0.0), 0.0, 0.0);
// The footprint cloud shadows read the shape with, and whether they take the climate over the camera (one read per
// invocation) instead of over each point: abza/sky/VolumetricLight.glsl sets ABZA_CC_SHADOW_VL_FOOTPRINT and the camera's
// climate for its samples, all near the camera, but for the world-space fog's march
float abzaCCShadowFootprint = ABZA_CC_SHADOW_FOOTPRINT;
bool abzaCCShadowCameraClimate = false;
bool abzaCCCameraClimateRead = false;
vec4 abzaCCCameraClimate = vec4(0.0);
bool abzaCCLoaded = false;
// What reading the density takes (abzaCCLoadField), and what only the march takes (abzaCCLoadMarch: the look, the detail
// and the wakes, so the other programs leave those textures unbound)
bool abzaCCFieldLoaded = false;

// The camera's horizontal position within a texture's period (blocks), in cloud space for a wind offset. 65536 blocks
// are a whole number of every period, so the block coordinates are taken modulo 65536 first, exactly, which keeps the
// float precise anywhere in the world.
vec2 abzaCCOrigin(float period, vec2 offset) {
    return mod(vec2(cameraPositionInt.xz & 65535) + cameraPositionFract.xz - offset, period);
}

void abzaCCLoad() {
    abzaCCLoaded = true;
    abzaCC.on = false;
    // t0 magic, protocol, enabled, map texel; t2 layer base and top (world Y), coverage add, density scale. The missing
    // texture's values are 0 to 1, so the magic turns it down.
    vec4 head = texelFetch(scCloudsInfo, ivec2(0, 0), 0);
    vec4 layer = texelFetch(scCloudsInfo, ivec2(2, 0), 0);
    if (!abzaLinked(head.xy, ABZA_SC_CLOUDS_MAGIC, ABZA_SC_CLOUDS_PROTOCOL) || head.z < 0.5 || layer.y <= layer.x) {
        return;
    }
    abzaCC.on = true;
    abzaCC.base = layer.x - cameraPosition.y;
    abzaCC.top = layer.y - cameraPosition.y;
    abzaCC.invThickness = 1.0 / (layer.y - layer.x);
    abzaCC.radius = abzaCameraRadius();
    abzaCC.curve = 0.5 / abzaCC.radius;
    abzaCC.amount = layer.z;
    abzaCC.extinction = max(layer.w, 0.0);
    abzaCC.mapPeriod = ABZA_CC_MAP_SIZE * max(head.w, 1.0);
}

// What the density takes: the wind, the periods, rain and thunder, the map
void abzaCCLoadField() {
    if (abzaCCFieldLoaded) {
        return;
    }
    abzaCCFieldLoaded = true;
    // t1 wind offset, clock, rain; t3 periods and erosion; t7 heal, thunder, map centre
    vec4 wind = texelFetch(scCloudsInfo, ivec2(1, 0), 0);
    vec4 periods = texelFetch(scCloudsInfo, ivec2(3, 0), 0);
    vec4 extra = texelFetch(scCloudsInfo, ivec2(7, 0), 0);
    abzaCC.storm = vec2(0.3 * wind.w + 0.15 * extra.y, extra.y);
    abzaCC.stormMap = 0.3 * 0.25 * (floor(wind.w * 4.0 + 0.5) + floor(extra.y * 4.0 + 0.5));
    abzaCC.erosion = ABZA_CC_EROSION * max(periods.w, 0.0);
    abzaCC.clock = wind.z;
    abzaCC.heal = max(extra.x, 0.1);

    abzaCC.noisePeriod = max(periods.z, 1.0);
    abzaCC.shapePeriod = max(periods.x, 1.0);
    abzaCC.detailPeriod = max(periods.y, 1.0) / ABZA_CC_DETAIL_FREQUENCY;
    abzaCC.noiseOrigin = abzaCCOrigin(abzaCC.noisePeriod, wind.xy);
    abzaCC.mapOrigin = abzaCCOrigin(abzaCC.mapPeriod, vec2(0.0));
    abzaCC.mapCentre = vec2(cameraPositionInt.xz) + cameraPositionFract.xz - extra.zw;
    // The shapes rise one period and the detail drifts a few periods (abzaCCLoadMarch) every 4096 seconds of the clock,
    // so the clouds change as they go and both wrap with the clock
    abzaCC.shapeOrigin = vec3(0.0, cameraPosition.y * ABZA_CC_SHAPE_VERTICAL + abzaCC.clock / 4096.0 * abzaCC.shapePeriod, 0.0);
    abzaCC.shapeOrigin.xz = abzaCCOrigin(abzaCC.shapePeriod, wind.xy);
}

// What only the march takes: the look, the detail, the wakes' window (once, after abzaCCLoadField)
void abzaCCLoadMarch() {
    // t1 wind offset; t4 tint and ambient; t5 phase and powder; t6 the disturbance window
    vec4 wind = texelFetch(scCloudsInfo, ivec2(1, 0), 0);
    vec4 colour = texelFetch(scCloudsInfo, ivec2(4, 0), 0);
    vec4 phase = texelFetch(scCloudsInfo, ivec2(5, 0), 0);
    vec4 disturb = texelFetch(scCloudsInfo, ivec2(6, 0), 0);
    abzaCC.tint = colour.rgb;
    abzaCC.ambient = colour.a;
    abzaCC.gForward = clamp(phase.x, -0.95, 0.95);
    abzaCC.gBack = clamp(phase.y, -0.95, 0.95);
    abzaCC.forwardShare = clamp(phase.z, 0.0, 1.0);
    abzaCC.powder = phase.w;
    abzaCC.detailTexel = abzaCC.detailPeriod / ABZA_CC_DETAIL_SIZE;
    abzaCC.detailOrigin = vec3(0.0, cameraPosition.y, 0.0) + vec3(8.0, 4.0, 6.0) * (abzaCC.clock / 4096.0 * abzaCC.detailPeriod);
    abzaCC.detailOrigin.xz += abzaCCOrigin(abzaCC.detailPeriod, wind.xy);
    float disturbTexel = max(disturb.w, 0.1);
    abzaCC.disturbPeriod = ABZA_CC_DISTURB_SIZE * disturbTexel;
    abzaCC.disturbHalf = abzaCC.disturbPeriod * 0.5 - disturbTexel;
    abzaCC.disturbOrigin = vec3(abzaCCOrigin(abzaCC.disturbPeriod.x, wind.xy).x, cameraPosition.y, abzaCCOrigin(abzaCC.disturbPeriod.z, wind.xy).y);
    abzaCC.disturbCentre = vec3(cameraPositionInt) + cameraPositionFract - vec3(wind.x, 0.0, wind.y) - disturb.xyz;
}

// True while the mod's clouds are drawn: the mod writes them and this dimension is one of its
bool abzaCompanionClouds() {
    if (!abzaCCLoaded) {
        abzaCCLoad();
    }
    return abzaCC.on;
}

// Whether the half-resolution pass marches a checkerboard of its texels (the camera well outside the layer)
bool abzaCCCarries() {
    return abzaCC.base > ABZA_CC_CARRY_DISTANCE || abzaCC.top < -ABZA_CC_CARRY_DISTANCE;
}

// Height of a point (relative to the camera) above the camera's height, less the planet's curve under it
float abzaCCHeight(vec3 pos) {
    return pos.y + dot(pos.xz, pos.xz) * abzaCC.curve;
}

// Distances t1 <= t2 along a ray where its height (abzaCCHeight) equals level; false where it never does. The far root of
// a ray with no horizontal part is at about 1e20.
bool abzaCCCrossings(vec3 origin, vec3 dir, float level, out float t1, out float t2) {
    float a = max(dot(dir.xz, dir.xz) * abzaCC.curve, 1e-20);
    float b = dir.y + 2.0 * abzaCC.curve * dot(origin.xz, dir.xz);
    float c = abzaCCHeight(origin) - level;
    float discriminant = b * b - 4.0 * a * c;
    t1 = -1.0;
    t2 = -1.0;
    if (discriminant < 0.0) {
        return false;
    }
    float q = -0.5 * (b + (b < 0.0 ? -sqrt(discriminant) : sqrt(discriminant)));
    float r1 = q / a;
    float r2 = abs(q) > 1e-20 ? c / q : r1;
    t1 = min(r1, r2);
    t2 = max(r1, r2);
    return true;
}

// Where a ray from origin (relative to the camera) is inside the layer: from start (0 inside it) to end. False where it
// never enters it; below the layer, rays that reach the ground (planetIntersection >= 0) miss it, as libs/Cloud.glsl decides.
bool abzaCCLayerSpan(vec3 origin, vec3 dir, float planetIntersection, out float start, out float end) {
    start = 0.0;
    end = -1.0;
    float height = abzaCCHeight(origin);
    float base1, base2, top1, top2;
    bool baseCrossed = abzaCCCrossings(origin, dir, abzaCC.base, base1, base2);
    bool topCrossed = abzaCCCrossings(origin, dir, abzaCC.top, top1, top2);
    if (height < abzaCC.base) {
        // Below: in through the base on the way up, out through the top
        if (planetIntersection >= 0.0 || !baseCrossed || base2 <= 0.0) {
            return false;
        }
        start = base2;
        end = topCrossed ? top2 : 1e20;
    } else if (height <= abzaCC.top) {
        // Inside: out through the top, or through the base where the ray dips below it
        end = baseCrossed && base1 > 0.0 ? base1 : (topCrossed ? top2 : 1e20);
    } else {
        // Above: in through the top on the way down, out through the base or the top again
        if (!topCrossed || top1 <= 0.0) {
            return false;
        }
        start = top1;
        end = baseCrossed && base1 > 0.0 ? base1 : top2;
    }
    return end > start;
}

// Distance along a ray to where it enters the layer (0 from inside it); hit is false where it never does before the fade
float abzaCCLayerStart(vec3 origin, vec3 dir, float planetIntersection, out bool hit) {
    float start, end;
    hit = abzaCCLayerSpan(origin, dir, planetIntersection, start, end) && start < ABZA_CC_FADE_END;
    return start;
}

// How much of the rain falls at a place (0 to 1), softened over some 500 blocks: from the mod's fog map where the program
// has it (abza/sky/PlaceWeather.glsl), else from the storm darkness of the climate there
float abzaCCFalls(vec2 pos, vec4 climate) {
    #ifdef ABZA_FOG_KEPT
        if (abzaFogKeptOn()) {
            return abzaFallsAt(abzaWorldXZ(pos)).z;
        }
    #endif
    return clamp(climate.a / max(abzaCC.stormMap, 0.075), 0.0, 1.0);
}

// The climate over a point: the map's coverage with what rain and thunder add to it there, type, density / 2 and storm
// darkness with thunder's, read no farther than ABZA_CC_MAP_REACH from the map's centre (a point past it reads the climate
// where the line from the centre crosses that distance)
vec4 abzaCCClimate(vec2 pos) {
    vec2 fromCentre = abzaCC.mapCentre + pos;
    float distance2 = dot(fromCentre, fromCentre);
    if (distance2 > ABZA_CC_MAP_REACH * ABZA_CC_MAP_REACH) {
        pos -= fromCentre * (1.0 - ABZA_CC_MAP_REACH * inversesqrt(distance2));
    }
    vec4 climate = textureLod(scCloudsMap, (abzaCC.mapOrigin + pos) / abzaCC.mapPeriod, 0.0);
    if (abzaCC.storm.x > 0.0) {
        float falls = abzaCCFalls(pos, climate);
        climate.r += falls * abzaCC.storm.x;
        climate.a = max(climate.a, falls * abzaCC.storm.y);
    }
    return climate;
}

// The 2D noise over a point: coverage noise, type variation, curl (0.5 = none)
vec4 abzaCCNoise(vec2 pos) {
    return textureLod(scCloudsNoise, (abzaCC.noiseOrigin + pos) / abzaCC.noisePeriod, 0.0);
}

// A column's cover (0 to 1: the climate's amount moved by the coverage noise, about the share of the layer's volume
// that is cloud) and its cloud type
vec2 abzaCCCover(vec4 climate, vec4 noise) {
    float amount = clamp(climate.r + abzaCC.amount, 0.0, 1.0);
    float cover = clamp(amount + (noise.r - ABZA_CC_COVER_MIDDLE) * ABZA_CC_COVER_SPREAD, 0.0, 1.0) * min(amount * 10.0, 1.0);
    return vec2(cover, clamp(climate.g + (noise.g - 0.5) * 0.4, 0.0, 1.0));
}

// Share of a column's cloud at height h in the layer (0 base, 1 top) by type (0 stratus, 0.5 cumulus, 1 cumulonimbus):
// a rise and a fall (start and end of each) per type, blended; the long fall rounds the tops
float abzaCCProfile(float h, float type) {
    const vec4 stratus = vec4(0.0, 0.04, 0.1, 0.22);
    const vec4 cumulus = vec4(0.0, 0.08, 0.25, 0.7);
    const vec4 cumulonimbus = vec4(0.0, 0.05, 0.6, 1.0);
    vec4 shape = type < 0.5 ? mix(stratus, cumulus, type * 2.0) : mix(cumulus, cumulonimbus, type * 2.0 - 1.0);
    return smoothstep(shape.x, shape.y, h) * (1.0 - smoothstep(shape.z, shape.w, h));
}

// Nubis' coverage remap: what of a value (shape times profile) rises past 1 - cover, 0 to 1 (abzaCCCovered scales it by
// the cover). With the value at its largest (the profile alone) it bounds the density from above, which lets empty sky be
// skipped.
float abzaCCRemapCover(float value, float cover) {
    return clamp((value + cover - 1.0) * ABZA_CC_EDGE / max(cover, 1e-3), 0.0, 1.0);
}

float abzaCCCovered(float value, float cover) {
    return abzaCCRemapCover(value, cover) * cover;
}

// The base shape at a point (0 to 1): the shape volume's Perlin-Worley carved by its Worley fBm, its tops leaning
// downwind, at the mip level of the footprint (blocks)
float abzaCCShape(vec3 pos, float height, float h, float footprint) {
    vec2 shear = ABZA_CC_SHEAR * (h * h);
    vec3 coord = (abzaCC.shapeOrigin + vec3(pos.x + shear.x, height * ABZA_CC_SHAPE_VERTICAL, pos.z + shear.y)) / abzaCC.shapePeriod;
    float texel = abzaCC.shapePeriod / ABZA_CC_SHAPE_SIZE;
    vec4 shape = textureLod(scCloudsShape, coord, log2(max(footprint / texel, 1.0)));
    float worley = dot(shape.gba, vec3(0.625, 0.25, 0.125));
    float base = (shape.r - worley + 1.0) / (2.0 - worley);
    return clamp((base - ABZA_CC_SHAPE_LOW) / (ABZA_CC_SHAPE_HIGH - ABZA_CC_SHAPE_LOW), 0.0, 1.0);
}

// What entities carved at a point and hasn't healed: the disturbance's amount fading over the heal time from when
// it was carved; nothing outside its window. The time it was carved is a half float and may be up to 2 seconds off either
// way, so an age just below 0 counts as 0, not as a whole turn of the clock.
float abzaCCCarved(vec3 pos, float height) {
    vec3 point = vec3(pos.x, height, pos.z);
    if (any(greaterThan(abs(abzaCC.disturbCentre + point), abzaCC.disturbHalf))) {
        return 0.0;
    }
    vec2 carved = textureLod(scCloudsDisturb, (abzaCC.disturbOrigin + point) / abzaCC.disturbPeriod, 0.0).rg;
    return carved.r * clamp(1.0 - (mod(abzaCC.clock - carved.g + 4100.0, 4096.0) - 4.0) / abzaCC.heal, 0.0, 1.0);
}

// A point of the march, relative to the camera: its height over the camera's (abzaCCHeight) and in the layer (0 base, 1 top),
// the climate and the 2D noise there, its column's cover and cloud type (abzaCCCover)
struct AbzaCCPoint {
    vec3 pos;
    float height;
    float h;
    vec4 climate;
    vec4 noise;
    vec2 cover;
};

AbzaCCPoint abzaCCPointAt(vec3 pos, vec4 climate) {
    float height = abzaCCHeight(pos);
    vec4 noise = abzaCCNoise(pos.xz);
    return AbzaCCPoint(pos, height, (height - abzaCC.base) * abzaCC.invThickness, climate, noise, abzaCCCover(climate, noise));
}

// The cloud's value at a point, which is cloud where it is above 1 - cover (abzaCCCovered): the shape times the profile
// (abzaCCProfile), less what entities carved (so a wake closes from the cloud's densest parts as it heals) and eroded by the
// detail volume (wisps at the base, billows at the top, pushed by the curl noise) near the cloud's edge; footprint in blocks
float abzaCCValue(AbzaCCPoint p, float profile, float footprint) {
    float value = abzaCCShape(p.pos, p.height, p.h, footprint) * profile;
    value *= 1.0 - abzaCCCarved(p.pos, p.height);
    // (Read together with the shape, whatever it says)
    float detailLod = log2(max(footprint / abzaCC.detailTexel, 1.0));
    vec2 curl = (p.noise.ba - 0.5) * (ABZA_CC_CURL * (1.0 - p.h));
    vec3 coord = (abzaCC.detailOrigin + vec3(p.pos.x + curl.x, p.height, p.pos.z + curl.y)) / abzaCC.detailPeriod;
    float worley = dot(textureLod(scCloudsDetail, coord, detailLod).rgb, vec3(0.625, 0.25, 0.125));
    worley = clamp((worley - ABZA_CC_DETAIL_LOW) / (ABZA_CC_DETAIL_HIGH - ABZA_CC_DETAIL_LOW), 0.0, 1.0);
    float erode = mix(worley, 1.0 - worley, clamp(p.h * 5.0, 0.0, 1.0)) * abzaCC.erosion * (1.0 - smoothstep(2.0, 4.0, detailLod));
    erode = min(erode, 0.9);
    // (A point the shape alone leaves clear keeps its value: how near cloud is)
    return value + p.cover.x > 1.0 ? (value - erode) / (1.0 - erode) : value;
}

#ifdef ABZA_CC_ROOMS
    #include "/abza/sky/CloudRooms.glsl"
#endif

// Density along the light from a point (times blocks): taps over segments that grow by ABZA_CLOUD_LIGHT_GROWTH each up to
// ABZA_CC_LIGHT_REACH of the layer, spread in a cone around the light (axes cone), with the point's climate (and its cover
// for the first ABZA_CLOUD_LIGHT_NEAR taps). Shape only. (Without branches, so the taps' textures are read together.)
float abzaCCLightDepth(AbzaCCPoint p, vec3 lightDir, mat2x3 cone) {
    float segment = ABZA_CC_LIGHT_REACH * (ABZA_CLOUD_LIGHT_GROWTH - 1.0) / (abzaCC.invThickness * (pow(ABZA_CLOUD_LIGHT_GROWTH, float(ABZA_CC_LIGHT_TAPS)) - 1.0));
    float along = 0.0;
    float depth = 0.0;
    // Each tap a golden angle round the cone from the last
    vec2 spread = vec2(ABZA_CC_CONE, 0.0);
    for (int i = 0; i < ABZA_CC_LIGHT_TAPS; i++) {
        float reach = along + segment * 0.5;
        vec3 tap = p.pos + lightDir * reach + (cone * spread) * reach;
        spread = goldenRotate * spread;
        along += segment;
        float height = abzaCCHeight(tap);
        float h = (height - abzaCC.base) * abzaCC.invThickness;
        vec2 cover = i < ABZA_CLOUD_LIGHT_NEAR ? p.cover : abzaCCCover(p.climate, abzaCCNoise(tap.xz));
        depth += abzaCCCovered(abzaCCShape(tap, height, h, segment * 2.0) * abzaCCProfile(h, cover.y), cover.x) * segment;
        segment *= ABZA_CLOUD_LIGHT_GROWTH;
    }
    return depth;
}

// Whether a point is in a cloud, with the climate of a point near it
bool abzaCCInside(vec3 pos, vec4 climate, float footprint) {
    AbzaCCPoint p = abzaCCPointAt(pos, climate);
    return abzaCCValue(p, abzaCCProfile(p.h, p.cover.y), footprint) + p.cover.x > 1.0;
}

// The offset of a ray's march (0 to 1): blue noise over the screen, each pixel's going round evenly over the frames that
// march it (every other one where the half-resolution pass marches a checkerboard)
float abzaCCOffset() {
    float offset = texelFetch(noisetex, ivec2(CLOUD_PIXEL.xy) & 63, 0).x;
    #ifdef TAA
        int marched = frameCounter;
        #ifdef ABZA_CLOUD_MARCH
            marched >>= int(abzaCCCarries());
        #endif
        offset = fract(offset + float(marched & 1023) * 0.61803399);
    #endif
    return offset;
}

float abzaCCHenyeyGreenstein(float mu, float g) {
    float g2 = g * g;
    return (1.0 - g2) / (4.0 * PI * pow(1.0 + g2 - 2.0 * g * mu, 1.5));
}

// The two-lobe phase toward the light, 1 for scattering alike in every direction, ABZA_CC_PHASE_SHARE of it with the rest
// alike in every direction (light scattered many times); scale flattens both lobes (the multiple-scattering octaves)
float abzaCCPhase(float mu, float scale) {
    float lobes = 4.0 * PI * mix(abzaCCHenyeyGreenstein(mu, abzaCC.gBack * scale), abzaCCHenyeyGreenstein(mu, abzaCC.gForward * scale), abzaCC.forwardShare);
    return mix(1.0, lobes, ABZA_CC_PHASE_SHARE);
}

// Sunlight and moonlight reaching a point of the layer through the atmosphere, as libs/Cloud.glsl lights its clouds
void abzaCCSunLight(vec3 pos, vec3 sunDir, out vec3 sunLight, out vec3 moonLight) {
    float radius = abzaCC.radius + abzaCCHeight(pos);
    float cosSun = dot(normalize(vec3(pos.x, radius, pos.z)), sunDir);
    vec3 sunAbsorption, moonAbsorption;
    atmosphereAbsorptionDoubleSideLUT(radius, cosSun, sunAbsorption, moonAbsorption);
    float horizon = cosSun * abs(cosSun);
    sunAbsorption *= atmosphereAbsorptionGround(horizon, radius);
    moonAbsorption *= atmosphereAbsorptionGround(-horizon, radius);
    sunLight = 10.0 * SUNLIGHT_BRIGHTNESS * ABZA_DAY_LIGHT * sunAbsorption;
    moonLight = 10.0 * SUNLIGHT_BRIGHTNESS * ABZA_DAY_LIGHT * nightBrightness * moonAbsorption;
}

// The three octaves' phases toward a light, with their contributions
vec3 abzaCCPhases(float mu) {
    return vec3(abzaCCPhase(mu, 1.0), ABZA_CC_OCTAVE_B * abzaCCPhase(mu, 0.5), ABZA_CC_OCTAVE_B * ABZA_CC_OCTAVE_B * abzaCCPhase(mu, 0.25));
}

// A ray of the march: where it is marched, from start to end (blocks along it), in so many full steps that grow with the
// distance, t(u) = (start + ABZA_CC_NEAR) e^(growth u) - ABZA_CC_NEAR, the first one at u = offset
struct AbzaCCRay {
    vec3 origin;
    vec3 dir;
    float start;
    float end;
    float steps;
    float growth;
    float offset;
};

// How far its march has come: the next full step (u), up to where the ray is known to be clear or behind it (blocks), the
// samples taken, whether the last ones were double steps through empty sky
struct AbzaCCMarch {
    float u;
    float clear;
    int taken;
    bool skipping;
};

// What lights the clouds on a ray: the octaves' phases and the powder's shares toward the sun (x) and the moon (y), the sky's
// light; at the first cloud, the sun's and the moon's light, the direction light is marched in and the axes of its cone
struct AbzaCCLights {
    vec3 sunPhases;
    vec3 moonPhases;
    vec2 powderShares;
    vec3 sky;
    vec3 sun;
    vec3 moon;
    vec3 dir;
    mat2x3 cone;
};

// What a march has found: the clouds' light, what they let through, their distances times their weights and the weights, the
// distance of the first hit (-1 for none), and the blocks of rooms since: the mean distance leaves them out, so that the share
// of the cloud in front of a wall (abzaCloudShare) doesn't depend on what is behind the wall
struct AbzaCCSum {
    vec3 light;
    float transmittance;
    float depths;
    float weights;
    float first;
    float rooms;
};

// The march of a ray through the layer, up to a surface at backDepth (0 for none): false where it holds no clouds
bool abzaCCRayThrough(vec3 origin, vec3 dir, float planetIntersection, float backDepth, out AbzaCCRay ray) {
    float start, end;
    if (!abzaCCLayerSpan(origin, dir, planetIntersection, start, end)) {
        return false;
    }
    if (backDepth > 1e-5) {
        end = min(end, backDepth);
    }
    end = min(end, ABZA_CC_FADE_END);
    // From inside the layer the march starts where the clouds around the camera do
    bool within = start <= 0.0;
    start = max(start, ABZA_CC_CLEAR_END);
    if (end <= start) {
        return false;
    }
    float offset = abzaCCOffset();
    #ifdef ABZA_CC_ROOMS
        // From inside a room it starts at the outside air
        abzaCCFindAir(origin, dir, start, end, offset);
        start = max(start, abzaCCAirFrom);
        if (end <= start) {
            return false;
        }
    #endif
    float steps = float(ABZA_CC_STEPS) * (within ? 1.25 : 1.0);
    ray = AbzaCCRay(origin, dir, start, end, steps, log((end + ABZA_CC_NEAR) / (start + ABZA_CC_NEAR)) / steps, offset);
    return true;
}

// Full steps on to the next cloud: false where there is none before the ray's end. t: the first point in it; climate: there.
// Where the coverage and profile alone leave no cloud (read from the 2D textures only), the march goes on in double steps and
// steps back half of one where cloud may begin
bool abzaCCNextCloud(AbzaCCRay ray, float pixelSpan, inout AbzaCCMarch march, out float t, out vec4 climate) {
    t = 0.0;
    climate = vec4(0.0);
    for (; march.taken < ABZA_CC_MAX_STEPS && march.u < ray.steps; march.taken++) {
        t = (ray.start + ABZA_CC_NEAR) * exp(ray.growth * march.u) - ABZA_CC_NEAR;
        vec3 pos = ray.origin + ray.dir * t;
        climate = abzaCCClimate(pos.xz);
        AbzaCCPoint p = abzaCCPointAt(pos, climate);
        float value = abzaCCProfile(p.h, p.cover.y);
        if (t > ABZA_CC_CLOSE) {
            if (value + p.cover.x <= 1.0) {
                march.skipping = true;
                march.clear = t;
                march.u += 2.0;
                continue;
            }
            if (march.skipping) {
                march.skipping = false;
                march.u = max(march.u - 1.0, 0.0);
                continue;
            }
        }
        if (value + p.cover.x > 1.0) {
            value = abzaCCValue(p, value, max(t * pixelSpan, ray.growth * (t + ABZA_CC_NEAR) * ABZA_CC_FOOTPRINT_STEP));
            if (value + p.cover.x > 1.0) {
                return true;
            }
        }
        // (Half a step where cloud is near, so thin ones are met whatever the offset)
        march.clear = t;
        march.u += value + p.cover.x > 1.0 - ABZA_CC_NEARLY ? 0.5 : 1.0;
    }
    return false;
}

// Looks for a cloud's edge between the last clear point of the march and the point met in it, with the climate there
void abzaCCFindEdge(AbzaCCRay ray, float pixelSpan, float inside, vec4 climate, inout AbzaCCMarch march) {
    for (int k = 0; k < ABZA_CLOUD_EDGE_STEPS; k++) {
        float middle = 0.5 * (march.clear + inside);
        if (abzaCCInside(ray.origin + ray.dir * middle, climate, middle * pixelSpan)) {
            inside = middle;
        } else {
            march.clear = middle;
        }
    }
}

// What lights a ray's clouds, before the first one is met; atmosphere and skyColorUp as abzaCompanionCloud takes them
AbzaCCLights abzaCCRayLights(vec3 dir, vec3 sunDir, vec3 atmosphere, vec3 skyColorUp) {
    float mu = dot(dir, sunDir);
    return AbzaCCLights(
        abzaCCPhases(mu), abzaCCPhases(-mu),
        min(0.6 * abzaCC.powder, 0.95) * (1.0 - vec2(pow2(0.5 + 0.5 * mu), pow2(0.5 - 0.5 * mu))),
        (skyColorUp + atmosphere) * (0.5 / PI) * abzaCC.ambient,
        vec3(0.0), vec3(0.0), vec3(0.0, 1.0, 0.0), mat2x3(0.0)
    );
}

// The direction the light is marched in: toward the stronger one of the sun's and the moon's; where the two are about alike,
// around the horizon, straight up, so that it doesn't jump from one side to the other
vec3 abzaCCLightDir(vec3 sunLight, vec3 moonLight, vec3 sunDir) {
    float sun = dot(sunLight, vec3(1.0));
    float moon = dot(moonLight, vec3(1.0));
    return normalize(mix(vec3(0.0, 1.0, 0.0), sun > moon ? sunDir : -sunDir, clamp(2.0 * abs(sun - moon) / max(sun + moon, 1e-9), 0.0, 1.0)));
}

// Two axes across a direction, for the cone of its taps
mat2x3 abzaCCAcross(vec3 dir) {
    vec3 across = normalize(cross(dir, abs(dir.y) < 0.99 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
    return mat2x3(across, cross(dir, across));
}

// The light a point of a cloud scatters toward the camera: the sun's and the moon's by the light marched toward them, three of
// Wrenninge's multiple-scattering octaves (ABZA_CC_OCTAVE_A and _B, c = 0.5), the two-lobe phase and powder faded toward the
// light; the sky's by height in the layer. density: the cloud's there, 0 to 1; scale: the mod's, with the climate's
vec3 abzaCCScattered(AbzaCCPoint p, float density, float scale, AbzaCCLights lights) {
    float lightDepth = abzaCCLightDepth(p, lights.dir, lights.cone) * scale * ABZA_CC_LIGHT_EXTINCTION;
    vec3 octaves = exp(-lightDepth * vec3(1.0, ABZA_CC_OCTAVE_A, ABZA_CC_OCTAVE_A * ABZA_CC_OCTAVE_A));
    vec2 direct = vec2(dot(lights.sunPhases, octaves), dot(lights.moonPhases, octaves)) * (1.0 - lights.powderShares * exp(-ABZA_CC_POWDER_LENGTH * density * scale));
    vec3 sky = lights.sky * mix(ABZA_CC_AMBIENT_BASE, 1.0, clamp(p.h, 0.0, 1.0));
    return (lights.sun * direct.x + lights.moon * direct.y + sky) * abzaCC.tint * (1.0 - 0.6 * p.climate.a);
}

// Short steps through a cloud from its edge (march.clear) on, the first one so many blocks long, each adding its light by
// Hillaire's integration
void abzaCCThroughCloud(AbzaCCRay ray, float pixelSpan, float stepLength, AbzaCCLights lights, inout AbzaCCMarch march, inout AbzaCCSum sum) {
    for (; march.taken < ABZA_CC_MAX_STEPS && march.clear < ray.end; march.taken++) {
        float fullStep = ray.growth * (march.clear + ABZA_CC_NEAR);
        stepLength = min(min(stepLength, fullStep), ray.end - march.clear);
        float t = march.clear + stepLength * 0.5;
        vec3 pos = ray.origin + ray.dir * t;
        AbzaCCPoint p = abzaCCPointAt(pos, abzaCCClimate(pos.xz));
        float value = abzaCCValue(p, abzaCCProfile(p.h, p.cover.y), max(t * pixelSpan, stepLength * ABZA_CC_FOOTPRINT_STEP));
        float density = abzaCCCovered(value, p.cover.x);
        march.clear += stepLength;
        if (density <= 0.0) {
            // Out of the cloud once well clear of it, or where steps are full ones again
            if (value + p.cover.x < 1.0 - ABZA_CC_NEARLY || stepLength >= fullStep) {
                break;
            }
            stepLength *= ABZA_CLOUD_FINE_GROWTH;
            continue;
        }
        #ifdef ABZA_CC_ROOMS
            if (abzaCCRooms && march.clear - stepLength < abzaCCAirEnd) {
                float outside = abzaCCStepAir(march.clear, stepLength, t);
                sum.rooms += sum.first < 0.0 ? 0.0 : stepLength - outside;
                if (outside < 0.01 * stepLength) {
                    continue;
                }
                density *= outside / stepLength;
            }
        #endif
        density *= smoothstep(ABZA_CC_CLEAR_END, ABZA_CC_CLEAR_START, t);
        float scale = abzaCC.extinction * p.climate.b * 2.0;
        float extinction = density * scale * ABZA_CC_EXTINCTION * (1.0 - smoothstep(ABZA_CC_FADE_START, ABZA_CC_FADE_END, length(pos)));
        float stepTransmittance = exp(-extinction * stepLength);
        float weight = sum.transmittance * (1.0 - stepTransmittance);
        sum.light += weight * abzaCCScattered(p, density, scale, lights);
        sum.depths += weight * (t - sum.rooms);
        sum.weights += weight;
        sum.transmittance *= stepTransmittance;
        // (Seen from a room, a trace of cloud this side of a window doesn't count as where the cloud outside begins)
        #ifdef ABZA_CC_ROOMS
            bool begins = !abzaCCRooms || sum.transmittance < 0.9 || abzaCCAirTo(march.clear) > 0.99 * march.clear;
        #else
            const bool begins = true;
        #endif
        if (begins && sum.first < 0.0) {
            sum.first = t;
        }
        if (sum.transmittance < ABZA_CC_OPAQUE) {
            break;
        }
        stepLength *= ABZA_CLOUD_FINE_GROWTH;
    }
}

// The clouds along a ray from origin (relative to the camera), over baseColor, as realisticCloud returns them: the
// colour and how much the clouds cover what is behind (also in abzaCloudBlend), cloudDepth the transmittance-weighted mean
// distance of the cloud (-1 for none), which the half-resolution history reprojects at. atmosphere: the air's light
// along the ray (aerial perspective and, with skyColorUp, the sky's light on the clouds); backDepth clips the ray at a
// surface (0 for none).
//
// One cloud after another: full steps to it, its edge, short steps through it (in loops of their own, so that the pixels a GPU
// works on together do the same work at the same time). The full steps start from an offset of each pixel's own that changes
// every frame; the short ones from the edge, the same ones whatever the offset was, so what shows of the cloud and its light
// don't depend on the offset (no grain) and its relief isn't averaged over a full step. The march ends where 3% of the
// background is left.
vec4 abzaCompanionCloud(
    vec3 baseColor, vec3 atmosphere, vec3 origin, vec3 rayDir, vec3 sunDir, vec3 skyColorUp, float planetIntersection, float backDepth, out float cloudDepth
) {
    cloudDepth = -1.0;
    abzaCloudBlend = 0.0;
    abzaCloudDepths = vec2(-1.0);
    AbzaCCRay ray;
    if (!abzaCCRayThrough(origin, rayDir, planetIntersection, backDepth, ray)) {
        return vec4(baseColor, 0.0);
    }
    abzaCCLoadField();
    abzaCCLoadMarch();
    AbzaCCLights lights = abzaCCRayLights(rayDir, sunDir, atmosphere, skyColorUp);
    AbzaCCMarch march = AbzaCCMarch(ray.offset, ray.start, 0, false);
    AbzaCCSum sum = AbzaCCSum(vec3(0.0), 1.0, 0.0, 0.0, -1.0, 0.0);
    float pixelSpan = ABZA_CC_PIXEL_SPAN;
    for (int cloud = 0; cloud < ABZA_CC_MAX_CLOUDS && sum.transmittance >= ABZA_CC_OPAQUE; cloud++) {
        float met;
        vec4 climate;
        if (!abzaCCNextCloud(ray, pixelSpan, march, met, climate)) {
            break;
        }
        abzaCCFindEdge(ray, pixelSpan, met, climate, march);
        if (cloud == 0) {
            abzaCCSunLight(origin + rayDir * met, sunDir, lights.sun, lights.moon);
            lights.dir = abzaCCLightDir(lights.sun, lights.moon, sunDir);
            lights.cone = abzaCCAcross(lights.dir);
        }
        abzaCCThroughCloud(ray, pixelSpan, max(ABZA_CLOUD_FINE_STEP, met * pixelSpan), lights, march, sum);
        march.u = log((march.clear + ABZA_CC_NEAR) / (ray.start + ABZA_CC_NEAR)) / ray.growth + ray.offset;
    }
    if (sum.weights < 1e-5) {
        return vec4(baseColor, 0.0);
    }
    if (sum.transmittance < ABZA_CC_OPAQUE) {
        // The rest of the cloud is taken to look like what was marched
        sum.light /= 1.0 - sum.transmittance;
        sum.transmittance = 0.0;
    }
    float opacity = 1.0 - sum.transmittance;
    cloudDepth = sum.depths / sum.weights;
    abzaCloudDepths = vec2(cloudDepth, sum.first < 0.0 ? cloudDepth : sum.first);
    float aerial = exp(-cloudDepth / CLOUD_REALISTIC_FADE_DISTANCE);
    abzaCloudBlend = opacity;
    return vec4(baseColor * sum.transmittance + sum.light * aerial + atmosphere * (opacity * (1.0 - aerial)), opacity);
}

// The height (relative to the camera) of the clouds' cores, where cloud shadows read the density
float abzaCCShadowLevel() {
    return mix(abzaCC.base, abzaCC.top, ABZA_CC_SHADOW_CORE);
}

// Light let through the clouds from the light in lightDir, which crosses the height of their cores at place (relative to the
// camera): the density of the march there (without the detail), through the column a cloud of that type fills, fading out
// far from the camera and with a low light
float abzaCCShadowAt(vec2 place, vec3 lightDir) {
    float level = abzaCCShadowLevel();
    vec3 pos = vec3(place.x, level, place.y);
    abzaCCLoadField();
    vec4 climate;
    if (abzaCCShadowCameraClimate) {
        if (!abzaCCCameraClimateRead) {
            abzaCCCameraClimateRead = true;
            abzaCCCameraClimate = abzaCCClimate(vec2(0.0));
        }
        climate = abzaCCCameraClimate;
    } else {
        climate = abzaCCClimate(pos.xz);
    }
    // The textures read together, with no branch between them
    vec4 noise = abzaCCNoise(pos.xz);
    float shape = abzaCCShape(pos, level, ABZA_CC_SHADOW_CORE, abzaCCShadowFootprint);
    vec2 cover = abzaCCCover(climate, noise);
    float density = abzaCCCovered(shape * abzaCCProfile(ABZA_CC_SHADOW_CORE, cover.y), cover.x);
    // The share of the layer a column of cloud of this type fills, along the light
    float column = (cover.y < 0.5 ? mix(0.15, 0.45, cover.y * 2.0) : mix(0.45, 0.8, cover.y * 2.0 - 1.0)) / (abzaCC.invThickness * max(lightDir.y, 0.3));
    float fade = (1.0 - smoothstep(ABZA_CC_FADE_START, ABZA_CC_FADE_END, length(pos.xz))) * smoothstep(0.02, 0.1, lightDir.y);
    float light = mix(ABZA_CC_SHADOW_LEAST, 1.0, exp(-ABZA_CC_SHADOW_DEPTH * density * column * abzaCC.extinction * climate.b * 2.0));
    return mix(1.0, light, fade);
}

// Light let through the clouds to a point (relative to the camera) from the light in lightDir. Points above the clouds' cores
// take no shadow.
float abzaCompanionCloudShadow(vec3 worldPos, vec3 lightDir) {
    // The light's crossing taken as over a flat world from the point's height (the curve adds little over the light's
    // way up to the layer)
    float below = abzaCCShadowLevel() - abzaCCHeight(worldPos);
    // (The light fades out of the shadow below 0.02, and the clouds at ABZA_CC_FADE_END)
    if (below <= 0.0 || lightDir.y <= 0.02) {
        return 1.0;
    }
    vec2 place = worldPos.xz + lightDir.xz * (below / lightDir.y);
    if (dot(place, place) > ABZA_CC_FADE_END * ABZA_CC_FADE_END) {
        return 1.0;
    }
    return abzaCCShadowAt(place, lightDir);
}

#endif
#endif
