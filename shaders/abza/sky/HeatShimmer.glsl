//
//  ABZA Shader: the picture bent by hot air, from Shaders Companion's heat (the mod's API.md, "Heat"): the air it
//  simulates around hot blocks, the ground under the open sky in hot places, and the hot air of worlds like the Nether.
//  The final program only: it moves where the finished picture is read, after everything that is kept from frame to frame.
//
//  Each pixel's ray finds how much hot air lies before what it sees, where that begins and how far away it is on average.
//  Air bends light by an angle, so what lies far behind the hot air moves, and what lies in it hardly does. The pattern is
//  noise that stands in the world and rises, looked up on spheres around the camera, each twice as far as the one before
//  and with cells twice as large: they cover some 30 of 1080 pixels on each, whatever the ray meets behind.
//

#ifndef ABZA_HEAT_SHIMMER_GLSL
#define ABZA_HEAT_SHIMMER_GLSL

#include "/abza/CompanionLink.glsl"
#include "/abza/WorldPlace.glsl"
#include "/abza/liquids/RainCover.glsl"

uniform sampler3D scHeatField;
uniform sampler2D scHeatInfo;

// The most each kind of hot air bends light, in radians (0.001 is about one pixel of 1080 at a field of view of 70)
#define ABZA_HEAT_BEND_BLOCKS 0.0075
#define ABZA_HEAT_BEND_GROUND 0.0068
#define ABZA_HEAT_BEND_AIR 0.0024
// The most a spyglass or a scope makes of it, in pixels of a screen 1080 high (each of the two patterns reaches 1.8 at most)
#define ABZA_HEAT_MOST_PIXELS 8.0
// The pattern's cells, in the same pixels
#define ABZA_HEAT_CELL_PIXELS 30.0
// The blocks between two looks into the field, and the most of them
#define ABZA_HEAT_STEP 1.5
#define ABZA_HEAT_STEPS 36
// The hot layer over the ground, in blocks, and how far it is followed
#define ABZA_HEAT_LAYER 1.5
#define ABZA_HEAT_GROUND_REACH 224.0
#define ABZA_HEAT_GROUND_STEPS 14
// How far the hot air of a whole world is followed
#define ABZA_HEAT_AIR_REACH 112.0

// Hot air on a pixel's way: how strongly it bends light there (0 to 1), its mean distance, and the distance it begins at
struct AbzaHotAir {
    float strength;
    float middle;
    float start;
};

const AbzaHotAir ABZA_NO_HOT_AIR = AbzaHotAir(0.0, 1.0, 1e6);

// The noise at a point given in its cells: two values around 0, smooth in all three directions
vec2 abzaHeatNoise(vec3 q) {
    vec3 cell = floor(q);
    vec3 part = q - cell;
    part = part * part * (3.0 - 2.0 * part);
    // Each layer of cells is the picture moved on by an odd number of texels each way
    vec2 uv = cell.xz + part.xz + 0.5 + mod(cell.y * vec2(37.0, 17.0), 64.0);
    vec2 low = textureLod(noisetex, uv / 64.0, 0.0).xy;
    vec2 high = textureLod(noisetex, (uv + vec2(37.0, 17.0)) / 64.0, 0.0).xy;
    return mix(low, high, part.y) * 2.0 - 1.0;
}

// The pattern in one size of cells (blocks), two layers of it that rise past each other. point is from the camera's block
vec2 abzaHeatCells(vec3 point, float size, float time, vec2 wind) {
    // 64 cells are a whole number of blocks: the pattern stays in place however far out the camera is
    float period = 64.0 * size;
    vec2 xz = (mod(vec2(cameraPositionInt.xz), period) + point.xz) / size;
    float tall = size * 1.7;
    float y = (mod(float(cameraPositionInt.y), 64.0 * tall) + point.y) / tall;
    // Large cells rise faster, as large plumes do
    float rise = (1.1 + 0.9 * sqrt(size)) / tall;
    vec2 drift = wind * 0.5 * time / size;
    vec3 first = vec3(xz.x - drift.x, y - mod(time * rise, 64.0), xz.y - drift.y);
    vec3 second = vec3(xz.y - drift.y + 23.0, y * 1.31 - mod(time * rise * 2.1, 64.0), xz.x - drift.x + 41.0);
    first.xz = mod(first.xz, 64.0);
    second.xz = mod(second.xz, 64.0);
    return abzaHeatNoise(first) + 0.8 * abzaHeatNoise(second);
}

// The pattern for hot air at a distance along a ray, from the spheres before and behind it
vec2 abzaHeatPattern(vec3 origin, vec3 dir, float blocks, float time, vec2 wind) {
    // How many blocks away a block covers one cell's pixels
    float whole = 0.5 * gbufferProjection[1].y * 1080.0 / ABZA_HEAT_CELL_PIXELS;
    float level = clamp(log2(blocks * 4.0 / whole), 0.0, 6.99);
    float part = fract(level);
    float size = 0.25 * exp2(floor(level));
    vec2 pattern = abzaHeatCells(origin + dir * (size * whole), size, time, wind) * (1.0 - part)
                 + abzaHeatCells(origin + dir * (size * 2.0 * whole), size * 2.0, time, wind) * part;
    // Two patterns mixed are flatter than one
    return pattern / sqrt((1.0 - part) * (1.0 - part) + part * part);
}

// The simulated hot air on the way to what the ray meets. low and high: the box that holds it, from the camera's block
AbzaHotAir abzaHeatOfBlocks(vec3 origin, vec3 dir, float blocks, vec3 low, vec3 high, vec2 fieldSize) {
    vec3 inverse = 1.0 / (mix(vec3(-1.0), vec3(1.0), greaterThanEqual(dir, vec3(0.0))) * max(abs(dir), vec3(1e-5)));
    vec3 a = (low - origin) * inverse;
    vec3 b = (high - origin) * inverse;
    vec3 near = min(a, b);
    vec3 far_ = max(a, b);
    float from = max(max(near.x, near.y), max(near.z, 0.3));
    float to = min(min(far_.x, far_.y), min(far_.z, blocks));
    if (to <= from) {
        return ABZA_NO_HOT_AIR;
    }
    vec3 size = fieldSize.xyx;
    vec3 base = vec3(cameraPositionInt & (ivec3(size) - 1)) + origin;
    float reach = abzaWindowReach(size.x);
    float sum = 0.0;
    float far = 0.0;
    float start = 1e6;
    for (int i = 0; i < ABZA_HEAT_STEPS; i++) {
        float left = to - from - float(i) * ABZA_HEAT_STEP;
        if (left <= 0.0) {
            break;
        }
        float width = min(left, ABZA_HEAT_STEP);
        float at = from + float(i) * ABZA_HEAT_STEP + 0.5 * width;
        vec3 way = dir * at;
        float heat = textureLod(scHeatField, (base + way) / size, 0.0).r;
        // Fades out before the field and its box end
        vec3 point = origin + way;
        vec3 edge = min(point - low, high - point);
        heat *= smoothstep(0.0, 4.0, min(edge.x, min(edge.y, edge.z))) * (1.0 - smoothstep(reach - 14.0, reach, max(abs(way.x), abs(way.z))));
        start = heat > 0.04 ? min(start, at - 0.5 * width) : start;
        sum += heat * width;
        far += heat * width * at;
    }
    return AbzaHotAir(1.0 - exp(-sum / 2.2), far / max(sum, 1e-4), start);
}

// The hot layer over the ground under the open sky: by the height over the rain's heightmap, so there is none in a cave or
// under a roof
AbzaHotAir abzaHeatOfGround(vec3 origin, vec3 dir, float blocks) {
    if (!abzaRainCoverReady()) {
        return ABZA_NO_HOT_AIR;
    }
    float to = min(blocks, ABZA_HEAT_GROUND_REACH);
    float sum = 0.0;
    float far = 0.0;
    float start = 1e6;
    float last = 3.0;
    // Steps that grow with the distance
    float grow = pow(ABZA_HEAT_GROUND_REACH / last, 1.0 / float(ABZA_HEAT_GROUND_STEPS));
    for (int i = 0; i < ABZA_HEAT_GROUND_STEPS && last < to; i++) {
        float next = min(last * grow, to);
        float at = 0.5 * (last + next);
        vec3 point = origin + dir * at;
        int top;
        if (abzaRainColumnTop(ivec2(floor(point.xz)) + cameraPositionInt.xz, top)) {
            float over = point.y + float(cameraPositionInt.y - top);
            float heat = over < -0.6 ? 0.0 : exp(-max(over, 0.0) / ABZA_HEAT_LAYER);
            start = heat > 0.1 ? min(start, last) : start;
            sum += heat * (next - last);
            far += heat * (next - last) * at;
        }
        last = next;
    }
    return AbzaHotAir(1.0 - exp(-sum / 28.0), far / max(sum, 1e-4), start);
}

// Hot air everywhere, in patches
AbzaHotAir abzaHeatOfAir(vec3 origin, vec3 dir, float blocks, float time) {
    float to = min(blocks, ABZA_HEAT_AIR_REACH);
    float middle = max(0.55 * to, 1.0);
    vec2 patches = abzaHeatCells(origin + dir * middle, 8.0, time, vec2(0.0));
    return AbzaHotAir((1.0 - exp(-max(to - 4.0, 0.0) / 60.0)) * smoothstep(-0.7, 0.9, patches.x), middle, 4.0);
}

// The distance to what a pixel shows behind glass and water, along its ray; far beyond the world for the sky.
// ahead: how much of a block on the ray lies along the view's axis
float abzaHeatDistance(vec2 coord, float ahead) {
    #if SR_ENABLE
        vec2 there = coord * renderScale;
    #else
        vec2 there = coord;
    #endif
    float depth = textureLod(depthtex1, there, 0.0).x;
    #ifdef LOD
        if (depth == 1.0) {
            float lodDepth = getLodDepthSolid(there);
            return lodDepth < 1.0 ? screenToViewDepthLod(lodDepth) / ahead : 1e5;
        }
    #endif
    return depth < 1.0 ? screenToViewDepth(depth) / ahead : 1e5;
}

// What the bent light of hot air adds: behind the hot air a thing moves by the share of its distance that lies behind
vec2 abzaHeatBend(AbzaHotAir air, float most, vec3 origin, vec3 dir, float blocks, float time, vec2 wind) {
    float strength = air.strength * most * clamp((blocks - air.middle) / blocks, 0.0, 1.0);
    return strength > 1e-5 ? strength * abzaHeatPattern(origin, dir, air.middle, time, wind) : vec2(0.0);
}

// Where the finished picture is read for a pixel
vec2 abzaHeatShimmer(vec2 coord) {
    if (isEyeInWater != 0 || textureSize(scHeatInfo, 0) != ivec2(4, 1)) {
        return coord;
    }
    vec4 head = texelFetch(scHeatInfo, ivec2(0, 0), 0);
    vec4 low = texelFetch(scHeatInfo, ivec2(1, 0), 0);
    vec4 high = texelFetch(scHeatInfo, ivec2(2, 0), 0);
    vec4 place = texelFetch(scHeatInfo, ivec2(3, 0), 0);
    float zoomed = min(1.0, ABZA_HEAT_MOST_PIXELS / (ABZA_HEAT_BEND_BLOCKS * 540.0 * gbufferProjection[1].y));
    vec3 most = zoomed * vec3(low.w * ABZA_HEAT_BEND_BLOCKS * HEAT_BLOCKS_STRENGTH, vec2(high.w * ABZA_HEAT_BEND_GROUND, place.z * ABZA_HEAT_BEND_AIR) * HEAT_PLACES_STRENGTH);
    if (!abzaLinked(head.xy, ABZA_SC_HEAT_MAGIC, ABZA_SC_HEAT_PROTOCOL) || max(most.x, max(most.y, most.z)) < 1e-5) {
        return coord;
    }
    vec3 viewDir = normalize(vec3((coord * 2.0 - 1.0 + gbufferProjection[2].xy) / vec2(gbufferProjection[0].x, gbufferProjection[1].y), -1.0));
    vec3 dir = mat3(gbufferModelViewInverse) * viewDir;
    vec3 origin = cameraPositionFract + gbufferModelViewInverse[3].xyz;
    float blocks = abzaHeatDistance(coord, -viewDir.z);
    float time = place.w;
    vec2 wind = place.xy;

    vec2 bend = vec2(0.0);
    float start = 1e6;
    if (most.x > 0.0) {
        AbzaHotAir air = abzaHeatOfBlocks(origin, dir, blocks, low.xyz, high.xyz, head.zw);
        bend += abzaHeatBend(air, most.x, origin, dir, blocks, time, wind);
        start = min(start, air.start);
    }
    if (most.y > 0.0) {
        AbzaHotAir air = abzaHeatOfGround(origin, dir, blocks);
        bend += abzaHeatBend(air, most.y, origin, dir, blocks, time, wind);
        start = min(start, air.start);
    }
    if (most.z > 0.0) {
        AbzaHotAir air = abzaHeatOfAir(origin, dir, blocks, time);
        bend += abzaHeatBend(air, most.z, origin, dir, blocks, time, vec2(0.0));
        start = min(start, air.start);
    }
    if (bend == vec2(0.0)) {
        return coord;
    }

    // An angle on the screen, none at its border, where there is nothing past it to show
    vec2 inside = min(coord, 1.0 - coord);
    bend *= 0.5 * vec2(gbufferProjection[0].x, gbufferProjection[1].y) * smoothstep(0.0, 0.03, min(inside.x, inside.y));
    // What stands before the hot air (the hand always) stays straight, and shows no second edge beside itself
    start = max(start, 1.2);
    for (int i = 0; i < 3; i++) {
        vec2 there = coord + bend;
        vec2 beside = sign(bend) * texelSize;
        float nearest = min(abzaHeatDistance(there, -viewDir.z), min(abzaHeatDistance(there + vec2(beside.x, 0.0), -viewDir.z), abzaHeatDistance(there + vec2(0.0, beside.y), -viewDir.z)));
        if (nearest >= start) {
            return there;
        }
        bend *= 0.45;
    }
    return coord;
}

#endif
